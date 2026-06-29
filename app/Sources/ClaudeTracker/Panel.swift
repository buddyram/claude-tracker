import SwiftUI
import AppKit

/// A borderless panel that can still become key so its buttons are clickable,
/// without stealing focus from your terminal (.nonactivatingPanel).
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the floating dot-board pill. Created lazily, toggled from the menu.
@MainActor
final class PanelController {
    static let shared = PanelController()
    private var panel: FloatingPanel?

    var isVisible: Bool { panel?.isVisible ?? false }

    func toggle() {
        if let panel, panel.isVisible {
            panel.orderOut(nil)
        } else {
            show()
        }
    }

    /// Show and focus (used when the user explicitly opens it).
    func show() {
        if panel == nil { build() }
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Show without stealing focus — for auto-opening at login.
    func showPassively() {
        if panel == nil { build() }
        panel?.orderFrontRegardless()
    }

    private func build() {
        let hosting = NSHostingView(
            rootView: CompactGridView().environmentObject(SessionStore.shared)
        )
        // Let the SwiftUI content drive the panel's size as sessions come and go.
        hosting.sizingOptions = [.preferredContentSize]

        let p = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 90, height: 48),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear         // only the rounded material shows
        p.hasShadow = true
        p.level = .floating                // stay above normal windows
        p.isMovableByWindowBackground = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = hosting
        p.setContentSize(hosting.fittingSize)
        p.setFrameAutosaveName("ClaudeTrackerPanel")   // remember position
        panel = p
    }
}
