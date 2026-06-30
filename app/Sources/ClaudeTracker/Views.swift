import SwiftUI
import AppKit

/// A colored status dot. Animation is time-driven via TimelineView so it keeps
/// running regardless of layout passes (an implicit one-shot animation gets
/// reset whenever the hosting view relayouts): pulse (working), blink
/// (permission), breathe (waiting), static otherwise.
struct StatusDot: View {
    let status: Status
    var size: CGFloat = 11

    var body: some View {
        if status.isAnimated {
            TimelineView(.animation) { context in
                dot(phase: phase(at: context.date))
            }
        } else {
            dot(phase: 1)
        }
    }

    /// 0…1 eased oscillation derived purely from the clock.
    private func phase(at date: Date) -> Double {
        let period = status.animationPeriod
        guard period > 0 else { return 1 }
        let t = date.timeIntervalSinceReferenceDate
        return (sin(2 * .pi * t / period) + 1) / 2
    }

    private func dot(phase p: Double) -> some View {
        Circle()
            .fill(status.color)
            .frame(width: size, height: size)
            .overlay {
                if status == .permission {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: size * 0.72, weight: .black))
                        .foregroundStyle(.white)
                }
            }
            .scaleEffect(scale(p))
            .opacity(opacity(p))
            .shadow(color: .black.opacity(0.35), radius: 1.5)            // legible on any wallpaper
            .shadow(color: status.color.opacity(glow ? 0.7 : 0), radius: glow ? 4 : 0)
    }

    private func scale(_ p: Double) -> CGFloat {
        switch status {
        case .working:    return 1.0 + 0.35 * p   // pulse
        case .permission: return 1.0 + 0.10 * p
        default:          return 1
        }
    }

    private func opacity(_ p: Double) -> Double {
        switch status {
        case .permission: return 0.3 + 0.7 * p    // blink
        case .waiting:    return 0.55 + 0.45 * p   // breathe
        default:          return 1
        }
    }

    private var glow: Bool {
        status == .permission || status == .working
    }
}

/// Allow / Deny buttons shown while a session awaits a permission decision.
struct DecisionButtons: View {
    let session: Session
    @EnvironmentObject var store: SessionStore
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 3 : 6) {
            button(systemName: "checkmark.circle.fill", tint: .green, allow: true)
            button(systemName: "xmark.circle.fill", tint: .red, allow: false)
        }
    }

    private func button(systemName: String, tint: Color, allow: Bool) -> some View {
        Button { store.decide(session, allow: allow) } label: {
            Image(systemName: systemName)
                .font(.system(size: compact ? 13 : 15))
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
        .help(allow ? "Allow" : "Deny")
    }
}

/// One row in the session list.
struct SessionRow: View {
    let session: Session

    var body: some View {
        HStack(spacing: 10) {
            StatusDot(status: session.state)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.project.isEmpty ? "(no project)" : session.project)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if session.awaiting {
                DecisionButtons(session: session)
            } else {
                Text(session.state.label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(session.state.color)
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .opacity(session.age > 300 ? 0.55 : 1)   // dim sessions gone quiet
    }

    private var detail: String {
        if session.state == .working && !session.tool.isEmpty {
            return "\(session.tool) · \(shortID)"
        }
        return shortID
    }

    private var shortID: String { String(session.id.prefix(8)) }
}

/// The shared session list, used by both the menu-bar panel and the window.
struct SessionListView: View {
    @EnvironmentObject var store: SessionStore
    var showFooter: Bool = true

    var body: some View {
        VStack(spacing: 0) {
            if store.sessions.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                    Text("No active Claude Code sessions")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(store.sessions) { SessionRow(session: $0) }
                    }
                    .padding(.vertical, 4)
                }
            }

            if showFooter {
                Divider()
                HStack {
                    Text("\(store.sessions.count) session\(store.sessions.count == 1 ? "" : "s")")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Quit") { NSApplication.shared.terminate(nil) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
        }
        .frame(minWidth: 300)
    }
}

/// The menu-bar dropdown panel: the list plus an "Open Window" affordance.
struct MenuPanel: View {
    @EnvironmentObject var store: SessionStore

    var body: some View {
        VStack(spacing: 0) {
            SessionListView(showFooter: false)
            Divider()
            Picker("", selection: Binding(
                get: { store.permissionMode },
                set: { store.setPermissionMode($0) }
            )) {
                Text("Terminal only").tag(PermissionMode.terminal)
                Text("Approve here").tag(PermissionMode.fallback)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .font(.system(size: 11))
            .padding(.horizontal, 10)
            .padding(.top, 6)
            Text(store.permissionMode == .fallback
                 ? "Permission prompts wait ~20s for ✓/✗ here, else fall back to the terminal."
                 : "Permission prompts appear in the terminal as usual.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.top, 2)
            Divider().padding(.top, 6)
            HStack {
                Button("Open Window") { PanelController.shared.toggle() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                Spacer()
                Text("\(store.sessions.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .frame(width: 320)
        .frame(maxHeight: 420)
    }
}

/// A minimal wrapping layout — packs dots left-to-right, wraps to a new row
/// when the window is too narrow. Lets the window shrink to just the dots.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0, rowHeight: CGFloat = 0
        var totalWidth: CGFloat = 0, totalHeight: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if rowWidth > 0, rowWidth + spacing + s.width > maxWidth {
                totalWidth = max(totalWidth, rowWidth)
                totalHeight += rowHeight + spacing
                rowWidth = 0; rowHeight = 0
            }
            rowWidth += (rowWidth > 0 ? spacing : 0) + s.width
            rowHeight = max(rowHeight, s.height)
        }
        totalWidth = max(totalWidth, rowWidth)
        totalHeight += rowHeight
        return CGSize(width: totalWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if x > bounds.minX, x + s.width > bounds.maxX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            sv.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowHeight = max(rowHeight, s.height)
        }
    }
}

/// The compact window: one animated dot per session, packed as tightly as
/// possible. Hover a dot for its project + state.
struct CompactGridView: View {
    @EnvironmentObject var store: SessionStore

    private let columns = 3

    /// Sessions chunked into rows of `columns` for a grid that grows upward.
    private var rows: [[Session]] {
        let s = store.sessions
        return stride(from: 0, to: s.count, by: columns).map {
            Array(s[$0 ..< min($0 + columns, s.count)])
        }
    }

    var body: some View {
        Group {
            if store.sessions.isEmpty {
                StatusDot(status: .unknown, size: 9)
                    .opacity(0.4)
            } else {
                VStack(alignment: .trailing, spacing: 2) {
                    ForEach(rows.indices, id: \.self) { i in
                        HStack(spacing: 2) {
                            ForEach(rows[i]) { cell($0) }
                        }
                    }
                }
            }
        }
        .padding(5)
        .fixedSize()   // hug the dots: ≤3 → one row, 9 → 3×3 grid
    }

    @ViewBuilder
    private func cell(_ s: Session) -> some View {
        if s.awaiting {
            HStack(spacing: 3) {
                dot(for: s)
                DecisionButtons(session: s, compact: true)
            }
            .padding(.horizontal, 3)
            .help("\(label(s)) — needs permission")
        } else {
            dot(for: s)
                .frame(width: 16, height: 16)   // room for pulse/glow
                .help("\(label(s)) — \(s.state.label) · click to focus terminal")
        }
    }

    /// A dot you can click to focus that session's terminal window.
    private func dot(for s: Session) -> some View {
        Button { store.focusTerminal(s) } label: {
            StatusDot(status: s.state, size: 11)
        }
        .buttonStyle(.plain)
        .disabled(s.tty == nil && s.cwd.isEmpty)
    }

    private func label(_ s: Session) -> String {
        s.project.isEmpty ? "(no project)" : s.project
    }
}

/// The aggregate glyph shown in the menu bar itself. Static (no animation —
/// animating a status item is glitchy and power-hungry); shape + color + a
/// session count keep it legible in every state.
struct MenuBarLabel: View {
    @EnvironmentObject var store: SessionStore

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: glyph)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(store.aggregateStatus.color)
            if !store.sessions.isEmpty {
                Text("\(store.sessions.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
            }
        }
    }

    /// Distinct shape per state so it reads even in monochrome / at a glance.
    private var glyph: String {
        switch store.aggregateStatus {
        case .permission: return "bell.badge.fill"     // needs you
        case .working:    return "bolt.fill"            // active
        case .waiting:    return "ellipsis.circle.fill" // your turn
        case .idle:       return "checkmark.circle.fill"// done
        case .stale:      return "moon.zzz.fill"
        case .unknown:    return "circle.dashed"
        }
    }
}
