import Foundation
import Combine

/// Watches ~/.claude-tracker/state/*.json (written by the hook script) and
/// publishes the current set of sessions. Polls on a short timer — the state
/// directory is tiny, so this is far simpler than FSEvents and plenty fast.
final class SessionStore: ObservableObject {
    /// Shared instance so the menu bar and the AppKit panel render the same data.
    static let shared = SessionStore()

    @Published private(set) var sessions: [Session] = []
    @Published var permissionMode: PermissionMode = .terminal

    /// Drop sessions we haven't heard from in this long — covers crashed
    /// sessions that never delivered a SessionEnd event.
    private let dropAfter: TimeInterval = 30 * 60

    private let stateDir: URL
    private var timer: Timer?

    init() {
        stateDir = FileManager.default
            .homeDirectoryForCurrentUser
            .appendingPathComponent(".claude-tracker/state", isDirectory: true)
    }

    func start() {
        guard timer == nil else { return }   // idempotent
        reload()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.reload()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func reload() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: stateDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            if !sessions.isEmpty { sessions = [] }
            return
        }

        var loaded: [Session] = []
        for url in files where url.pathExtension == "json" {
            guard
                let data = try? Data(contentsOf: url),
                let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }

            let ts = (raw["ts"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? Date.distantPast
            if Date().timeIntervalSince(ts) > dropAfter {
                try? fm.removeItem(at: url)   // garbage-collect dead sessions
                continue
            }

            let sid = raw["session_id"] as? String ?? url.deletingPathExtension().lastPathComponent
            let meta = readMeta(sessionId: sid)
            let session = Session(
                id: sid,
                project: raw["project"] as? String ?? "",
                cwd: raw["cwd"] as? String ?? "",
                state: Status(raw: raw["state"] as? String ?? "unknown"),
                event: raw["event"] as? String ?? "",
                tool: raw["tool"] as? String ?? "",
                timestamp: ts,
                requestId: raw["request_id"] as? String,
                awaiting: raw["awaiting"] as? Bool ?? false,
                tty: meta["tty"] as? String,
                termProgram: meta["term_program"] as? String
            )
            loaded.append(session)
        }

        let m = Config.mode()
        if m != permissionMode { permissionMode = m }

        // Attention first, then most-recently-active.
        loaded.sort {
            if $0.state.priority != $1.state.priority {
                return $0.state.priority > $1.state.priority
            }
            return $0.timestamp > $1.timestamp
        }

        // Only publish when something actually changed — avoids re-rendering
        // (and resetting the dot animations) on every poll.
        if loaded != sessions { self.sessions = loaded }
    }

    private func readMeta(sessionId: String) -> [String: Any] {
        let url = stateDir.deletingLastPathComponent()
            .appendingPathComponent("meta/\(sessionId).json")
        guard
            let data = try? Data(contentsOf: url),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return obj
    }

    /// Bring the terminal window/tab running this session to the front.
    func focusTerminal(_ session: Session) {
        DispatchQueue.global(qos: .userInitiated).async {
            // Prefer the hook-captured tty; fall back to live discovery for
            // sessions that predate meta capture (e.g. long-idle ones).
            var tty = session.tty
            if tty?.isEmpty != false { tty = self.discoverTTY(forCwd: session.cwd) }
            guard let tty, !tty.isEmpty else { return }

            let isITerm = (session.termProgram == "iTerm.app")
            let script = isITerm ? self.iTermScript(tty: tty) : self.terminalScript(tty: tty)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script]
            try? p.run()
        }
    }

    /// Find the claude process whose working directory best matches and return
    /// its tty. Best-effort fallback when no meta tty was recorded. claude is
    /// often launched in an ancestor of the session's logical cwd, so we accept
    /// the longest ancestor match (which also picks an exact match first).
    private func discoverTTY(forCwd cwd: String) -> String? {
        let target = trimSlash(cwd)
        guard !target.isEmpty else { return nil }
        let shell = """
        for p in $(pgrep -x claude); do \
          t=$(ps -o tty= -p $p | tr -d ' '); \
          c=$(lsof -a -d cwd -p $p -Fn 2>/dev/null | sed -n 's/^n//p' | head -1); \
          echo "$t|$c"; \
        done
        """
        let out = runShell("/bin/zsh", ["-c", shell])
        var best: (tty: String, length: Int)?
        for line in out.split(separator: "\n") {
            let parts = line.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { continue }
            let t = String(parts[0])
            let c = trimSlash(String(parts[1]))
            guard !t.isEmpty, t != "??", t != "?", !c.isEmpty else { continue }
            let matches = (c == target) || target.hasPrefix(c + "/")
            if matches, best == nil || c.count > best!.length {
                best = (t, c.count)
            }
        }
        return best.map { "/dev/" + $0.tty }
    }

    private func trimSlash(_ s: String) -> String {
        s.hasSuffix("/") ? String(s.dropLast()) : s
    }

    private func runShell(_ launch: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: launch)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func terminalScript(tty: String) -> String {
        """
        tell application "Terminal"
          activate
          repeat with w in windows
            try
              repeat with t in tabs of w
                if tty of t is "\(tty)" then
                  set selected of t to true
                  set frontmost of w to true
                  return
                end if
              end repeat
            end try
          end repeat
        end tell
        """
    }

    private func iTermScript(tty: String) -> String {
        """
        tell application "iTerm2"
          activate
          repeat with w in windows
            repeat with t in tabs of w
              repeat with s in sessions of t
                if tty of s is "\(tty)" then
                  select w
                  select t
                  select s
                  return
                end if
              end repeat
            end repeat
          end repeat
        end tell
        """
    }

    /// Flip the permission mode (writes config.json, which the hook reads).
    func setPermissionMode(_ mode: PermissionMode) {
        Config.setMode(mode)
        permissionMode = mode
    }

    /// Answer a pending PermissionRequest — the blocking hook is polling for this.
    func decide(_ session: Session, allow: Bool) {
        guard let rid = session.requestId else { return }
        let dir = stateDir.deletingLastPathComponent().appendingPathComponent("decisions")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(rid).json")
        let payload = ["behavior": allow ? "allow" : "deny"]
        if let data = try? JSONSerialization.data(withJSONObject: payload) {
            try? data.write(to: url)
        }
    }

    /// Highest-priority state across all sessions — drives the menu-bar icon.
    var aggregateStatus: Status {
        sessions.map(\.state).max(by: { $0.priority < $1.priority }) ?? .unknown
    }

    /// How many sessions are actively asking for the user's attention.
    var attentionCount: Int {
        sessions.filter { $0.state.needsAttention }.count
    }
}
