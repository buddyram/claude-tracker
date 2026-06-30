import SwiftUI
import AppKit

/// The status of a single Claude Code session, in priority order.
enum Status: String {
    case permission   // blinking red  — waiting for you to approve a tool
    case working      // pulsing blue  — actively running a turn / tool
    case waiting      // amber         — idle, waiting for your next prompt
    case idle         // solid green   — turn finished, nothing pending
    case stale        // gray          — no events for a while (maybe dead)
    case unknown

    init(raw: String) {
        self = Status(rawValue: raw) ?? .unknown
    }

    var color: Color {
        switch self {
        case .permission: return .red
        case .working:    return .blue
        case .waiting:    return .orange
        case .idle:       return .green
        case .stale:      return .gray
        case .unknown:    return .secondary
        }
    }

    var label: String {
        switch self {
        case .permission: return "Needs permission"
        case .working:    return "Working"
        case .waiting:    return "Waiting for input"
        case .idle:       return "Idle"
        case .stale:      return "Stale"
        case .unknown:    return "Unknown"
        }
    }

    /// Higher = more attention-grabbing. Drives the menu-bar aggregate dot.
    var priority: Int {
        switch self {
        case .permission: return 4
        case .working:    return 3
        case .waiting:    return 2
        case .idle:       return 1
        case .stale:      return 0
        case .unknown:    return -1
        }
    }

    /// States that should pull the user's eye to the menu bar.
    var needsAttention: Bool {
        self == .permission || self == .waiting
    }

    /// Animation period (seconds) for a full cycle; 0 = static.
    var animationPeriod: Double {
        switch self {
        case .working:    return 1.5   // pulse
        case .permission: return 0.9   // blink
        case .waiting:    return 3.0   // breathe
        default:          return 0
        }
    }

    var isAnimated: Bool { animationPeriod > 0 }

    /// Distinct SF Symbol per state — used for the menu-bar status item.
    var symbolName: String {
        switch self {
        case .permission: return "bell.badge.fill"
        case .working:    return "bolt.fill"
        case .waiting:    return "ellipsis.circle.fill"
        case .idle:       return "checkmark.circle.fill"
        case .stale:      return "moon.zzz.fill"
        case .unknown:    return "circle.dashed"
        }
    }

    var nsColor: NSColor {
        switch self {
        case .permission: return .systemRed
        case .working:    return .systemBlue
        case .waiting:    return .systemOrange
        case .idle:       return .systemGreen
        case .stale:      return .systemGray
        case .unknown:    return .secondaryLabelColor
        }
    }
}

/// One tracked Claude Code session.
struct Session: Identifiable, Equatable {
    let id: String          // session_id
    let project: String     // basename of cwd
    let cwd: String
    let state: Status
    let event: String       // last hook event name
    let tool: String        // last tool name (if any)
    let timestamp: Date
    let requestId: String?  // set while a PermissionRequest is pending
    let awaiting: Bool      // true when the app should offer Allow/Deny
    let tty: String?        // terminal device, e.g. /dev/ttys070 (from meta)
    let termProgram: String? // e.g. Apple_Terminal, iTerm.app

    var age: TimeInterval { Date().timeIntervalSince(timestamp) }
}
