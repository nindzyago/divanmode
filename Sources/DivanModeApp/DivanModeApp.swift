import SwiftUI
import AppKit
import GameController
import DivanModeCore

/// DivanMode lives in the menu bar and the Dock. Windows open only when asked for, never at launch.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Opens the settings window; set from SwiftUI, which has `openWindow`.
    private(set) static var openSettings: (() -> Void)?
    /// Cleanup to run at quit, such as restoring normal sleep.
    static var willTerminate: (() -> Void)?

    @discardableResult
    static func registerOpenSettings(_ open: @escaping () -> Void) -> Bool {
        openSettings = open
        return true
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Enable GameController background event monitoring immediately at process launch
        GCController.shouldMonitorBackgroundEvents = true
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

    /// Clicking the Dock icon opens settings. The menu bar icon can be hidden on a crowded
    /// menu bar (a TV-scaled display is only ~1024 points wide), so the Dock is the sure way in.
    /// Also when the window is already open: it may sit behind other windows or on another desktop.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Self.showSettings()
        return true
    }

    /// Open the settings window and put it in front of everything, on the current desktop.
    /// Activating the app alone left it behind other apps' windows, which then took the clicks.
    static func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if let open = openSettings {
            open()
        } else {
            print("DivanMode: settings requested before openWindow was available")
        }
        // openWindow creates the window on the next pass of the run loop
        DispatchQueue.main.async { bringSettingsToFront() }
    }

    static func bringSettingsToFront() {
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("settings") == true })
            ?? NSApp.windows.first(where: { $0.title == "DivanMode" && $0.canBecomeMain }) else { return }
        window.collectionBehavior.insert(.moveToActiveSpace)
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    /// Right-click on the Dock icon.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let item = NSMenuItem(title: "Открыть настройки", action: #selector(openSettingsFromMenu), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return menu
    }

    @objc private func openSettingsFromMenu() {
        Self.showSettings()
    }

    func applicationWillTerminate(_ notification: Notification) {
        Self.willTerminate?()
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
            MenuBarLabel(viewModel: viewModel)
        }
        .menuBarExtraStyle(.window)

        Window("DivanMode", id: "settings") {
            // Small minimum so it fits a TV-scaled display (e.g. 1024×640 points).
            SettingsView(viewModel: viewModel)
                .frame(minWidth: 680, idealWidth: 760, maxWidth: .infinity, minHeight: 460, idealHeight: 520, maxHeight: .infinity)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 760, height: 520)
        .commands { SettingsCommands() }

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

/// Menu bar icon. Also hands `openWindow` to the app delegate for Dock clicks.
private struct MenuBarLabel: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: viewModel.isEnabled && !viewModel.controllers.isEmpty ? "sofa.fill" : "sofa")
            .onAppear {
                AppDelegate.registerOpenSettings { openWindow(id: "settings") }
            }
    }
}

/// DivanMode → Settings… (⌘,) in the app menu, now that the app shows in the Dock.
private struct SettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // Commands are built at launch, before any view appears (the menu bar label may be
        // hidden on a crowded menu bar), so hand `openWindow` to the delegate from here.
        let _ = AppDelegate.registerOpenSettings { openWindow(id: "settings") }
        CommandGroup(replacing: .appSettings) {
            Button("Настройки…") { open("settings") }
                .keyboardShortcut(",")
        }
        // On a 1024-point menu bar the app's own menus cover the sofa icon, so the way back
        // to the windows has to be visible right in File, Window and Help as well.
        CommandGroup(replacing: .newItem) {
            Button("Открыть настройки") { open("settings") }
                .keyboardShortcut("n")
            Button("Редактор профилей") { open("profile-editor") }
        }
        CommandGroup(before: .windowList) {
            Button("Настройки DivanMode") { open("settings") }
            Button("Редактор профилей") { open("profile-editor") }
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button("Открыть настройки DivanMode") { open("settings") }
            Button("О DivanMode") { open("about") }
        }
    }

    private func open(_ id: String) {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: id)
    }
}
