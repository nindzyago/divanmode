import SwiftUI
import DivanModeCore

@main
struct DivanModeApp: App {
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(viewModel: viewModel)
                .frame(width: 300)
        } label: {
            Image(systemName: viewModel.isEnabled && !viewModel.controllers.isEmpty
                ? "gamecontroller.fill"
                : "gamecontroller")
        }
        .menuBarExtraStyle(.window)

        Window("DivanMode", id: "settings") {
            SettingsView(viewModel: viewModel)
                .frame(minWidth: 820, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)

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
