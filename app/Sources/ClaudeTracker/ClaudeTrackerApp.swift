import SwiftUI
import AppKit

@main
struct ClaudeTrackerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store: SessionStore = {
        let s = SessionStore.shared
        s.start()
        return s
    }()

    var body: some Scene {
        MenuBarExtra {
            MenuPanel()
                .environmentObject(store)
        } label: {
            MenuBarLabel()
                .environmentObject(store)
        }
        .menuBarExtraStyle(.window)
        // The detachable view is a custom borderless NSPanel (see PanelController),
        // not a SwiftUI Window scene — that's the only way to get a truly
        // chrome-less, title-bar-free translucent pill.
    }
}

/// Menu-bar-only app: no Dock icon. Also kicks off polling at launch in case
/// the window scene never appears.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
