import SwiftUI
import AppKit
import DivanModeCore

/// DivanMode lives in the menu bar. Windows open only when asked for, never at launch.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Don't let macOS reopen the settings window on login (window restoration).
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SwiftUI may still bring back a window that was open at quit; close it.
        DispatchQueue.main.async {
            for window in NSApp.windows where window.isVisible && window.canBecomeMain {
                window.close()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        false
    }

    /// Closing the settings window must not quit a menu bar app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct DivanModeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(viewModel: viewModel)
                .frame(width: 300)
        } label: {
            Image(systemName: viewModel.isEnabled && !viewModel.controllers.isEmpty
                ? "sofa.fill"
                : "sofa")
        }
        .menuBarExtraStyle(.window)

        Window("DivanMode", id: "settings") {
            // Small minimum so it fits a TV-scaled display (e.g. 1024×640 points).
            SettingsView(viewModel: viewModel)
                .frame(minWidth: 680, idealWidth: 860, minHeight: 460, idealHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 860, height: 580)

        Window("Input Monitor", id: "input-monitor") {
            InputMonitorView(viewModel: viewModel)
                .frame(minWidth: 500, minHeight: 400)
        }

        Window("Controller Test", id: "controller-test") {
            ControllerTestView(viewModel: viewModel)
                .frame(minWidth: 500, minHeight: 400)
        }

        Window("Profile Editor", id: "profile-editor") {
            ProfileEditorView(viewModel: viewModel)
                .frame(minWidth: 700, minHeight: 500)
        }

        Window("Rhythm Game", id: "rhythm-game") {
            RhythmGameView()
                .frame(minWidth: 500, minHeight: 450)
        }

        Window("About DivanMode", id: "about") {
            AboutView()
                .frame(width: 340, height: 260)
        }
    }
}
