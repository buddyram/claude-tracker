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

    private func primaryScreen() -> NSScreen? {
        NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main
    }

    /// Keep the dots pinned to the bottom-right corner of the primary screen,
    /// re-applied whenever the window resizes (the dot count changes).
    func pinBottomRight() {
        guard let panel, let vf = primaryScreen()?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: vf.maxX - panel.frame.width - 5,
                                     y: vf.minY + 5))
    }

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
        p.backgroundColor = .clear         // windowless — only the dots show
        p.hasShadow = false                // no window box; dots carry their own shadow
        p.level = .floating                // stay above normal windows
        p.isMovableByWindowBackground = false   // fixed in the corner
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = hosting

        // Size to the SwiftUI content, but guard against a 0×0 fitting size
        // before first layout (which would make the window invisible).
        hosting.layoutSubtreeIfNeeded()
        let fitted = hosting.fittingSize
        let size = (fitted.width > 10 && fitted.height > 10)
            ? fitted : NSSize(width: 120, height: 48)
        p.setContentSize(size)
        panel = p
        pinBottomRight()

        // The hosting view auto-resizes the window as sessions come and go;
        // re-pin to the corner each time so it never drifts.
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification, object: p, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.pinBottomRight() }
        }
    }
}
