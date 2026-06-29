import SwiftUI
import AppKit

@main
struct ClaudeTrackerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store: SessionStore = {
        let s = SessionStore()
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

        Window("Claude Sessions", id: "sessions") {
            CompactGridView()
                .environmentObject(store)
                .frame(minWidth: 44, minHeight: 30)
                .onAppear { store.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 120, height: 44)
    }
}

/// Menu-bar-only app: no Dock icon. Also kicks off polling at launch in case
/// the window scene never appears.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
