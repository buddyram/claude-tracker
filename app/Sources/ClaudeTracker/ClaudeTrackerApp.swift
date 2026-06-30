import SwiftUI
import AppKit
import Combine

/// Owns the menu-bar status item (classic NSStatusItem — far more reliable than
/// SwiftUI's MenuBarExtra) and the floating dot pill. Wired up from main.swift
/// via a plain AppKit entry point (a SwiftUI App with no real scene doesn't
/// reliably fire the launch lifecycle).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var cancellable: AnyCancellable?
    private let store = SessionStore.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)   // no Dock icon
        store.start()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        refreshButton()

        // Repaint the menu-bar glyph whenever sessions change.
        cancellable = store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                // Defer so SwiftUI has applied the change before we measure.
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.refreshButton()
                        self?.resizePanelIfLayoutChanged()
                    }
                }
            }

        // Always-visible surface, in case the menu-bar item is hidden behind a notch.
        PanelController.shared.showPassively()
    }

    private var lastLayoutSignature = ""

    /// Only relayout/resize the pill when the grid shape actually changes —
    /// forcing layout on every 0.5s poll resets the dots' animations.
    private func resizePanelIfLayoutChanged() {
        let awaiting = store.sessions.filter(\.awaiting).count
        let signature = "\(store.sessions.count)|\(awaiting)"
        guard signature != lastLayoutSignature else { return }
        lastLayoutSignature = signature
        PanelController.shared.updateSize()
    }

    private func refreshButton() {
        guard let button = statusItem?.button else { return }
        let agg = store.aggregateStatus
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [agg.nsColor]))
        let image = NSImage(systemSymbolName: agg.symbolName,
                            accessibilityDescription: "Claude sessions")
        image?.isTemplate = false
        button.image = image?.withSymbolConfiguration(config)
        button.imagePosition = .imageLeading
        button.title = store.sessions.isEmpty ? "" : " \(store.sessions.count)"
    }

    // MARK: Menu (rebuilt each open so checkmarks/labels stay live)

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let header = NSMenuItem(title: "Permissions", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let term = item("   Terminal only", #selector(setTerminal))
        term.state = store.permissionMode == .terminal ? .on : .off
        menu.addItem(term)

        let fb = item("   Approve in tracker (≈20s)", #selector(setFallback))
        fb.state = store.permissionMode == .fallback ? .on : .off
        menu.addItem(fb)

        menu.addItem(.separator())

        let panelVisible = PanelController.shared.isVisible
        menu.addItem(item(panelVisible ? "Hide Dots Window" : "Show Dots Window",
                          #selector(togglePanel)))

        let count = store.sessions.count
        let status = NSMenuItem(
            title: "\(count) session\(count == 1 ? "" : "s")", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        menu.addItem(.separator())
        menu.addItem(item("Quit Claude Tracker", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc private func setTerminal() { store.setPermissionMode(.terminal) }
    @objc private func setFallback() { store.setPermissionMode(.fallback) }
    @objc private func togglePanel() { PanelController.shared.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }
}
