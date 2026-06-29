import Foundation

enum PermissionMode: String {
    case terminal   // normal in-terminal prompt; tracker is read-only
    case fallback   // approve/deny in the tracker, falling back to terminal
}

/// Reads/writes ~/.claude-tracker/config.json, shared with the hook script.
enum Config {
    private static var url: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude-tracker/config.json")
    }

    static func read() -> [String: Any] {
        guard
            let data = try? Data(contentsOf: url),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return obj
    }

    static func mode() -> PermissionMode {
        PermissionMode(rawValue: read()["permission_mode"] as? String ?? "") ?? .terminal
    }

    static func setMode(_ mode: PermissionMode) {
        var obj = read()
        obj["permission_mode"] = mode.rawValue
        if obj["fallback_timeout"] == nil { obj["fallback_timeout"] = 20 }
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted])
        else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url)
    }
}
