import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DivanModeCore

/// Main settings window: live controller picture, per-stick tuning and pause rules.
struct SettingsView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            statusBar
            Divider()
            TabView {
                ControllerTab(viewModel: viewModel)
                    .tabItem { Label("Геймпад", systemImage: "gamecontroller") }
                SticksTab(viewModel: viewModel)
                    .tabItem { Label("Стики", systemImage: "l.joystick") }
                ExclusionsTab(viewModel: viewModel)
                    .tabItem { Label("Исключения", systemImage: "hand.raised") }
            }
            .padding(12)
        }
        .onAppear { viewModel.loadSettings() }
    }

    private var statusBar: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(statusColor)
                .frame(width: 9, height: 9)
            Text(statusText)
                .font(.callout)
            Spacer()
            if let name = viewModel.controllers.first?.name {
                Label(name, systemImage: "gamecontroller.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Геймпад не подключён")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Toggle("", isOn: Binding(get: { viewModel.isEnabled }, set: { _ in viewModel.toggle() }))
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var statusText: String {
        if !viewModel.isEnabled { return "Выключен" }
        if !viewModel.accessibilityGranted { return "Нет доступа: включите DivanMode в Универсальном доступе" }
        if let reason = viewModel.pauseReason { return "Пауза: \(reason)" }
        return "Работает — профиль «\(viewModel.activeProfileName ?? "—")»"
    }

    private var statusColor: Color {
        if !viewModel.isEnabled || !viewModel.accessibilityGranted { return .red }
        return viewModel.pauseReason == nil ? .green : .orange
    }
}

// MARK: - Controller

private struct ControllerTab: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 14) {
            LiveControllerPanel(live: viewModel.live)
            Text("Нажимайте кнопки и двигайте стики — они подсвечиваются на картинке.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }

}

/// Only this panel redraws when the controller moves, not the whole window.
private struct LiveControllerPanel: View {
    @ObservedObject var live: LiveInput

    var body: some View {
        VStack(spacing: 14) {
            DualShockView(inputStates: live.states)
                .padding(.horizontal, 20)
                .padding(.top, 8)
            HStack(spacing: 24) {
                readout("Последняя кнопка", live.lastPressed ?? "—")
                readout("Левый стик", stickText("Left Thumbstick"))
                readout("Правый стик", stickText("Right Thumbstick"))
            }
        }
    }

    private func readout(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.callout, design: .monospaced))
        }
    }

    private func stickText(_ prefix: String) -> String {
        let x = live.states["\(prefix) X Axis"] ?? 0
        let y = live.states["\(prefix) Y Axis"] ?? 0
        return String(format: "%+.2f  %+.2f", x, y)
    }
}

// MARK: - Sticks

private struct SticksTab: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        if viewModel.editableProfile == nil {
            Text("Профиль не найден в ~/.config/divanmode/profiles")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                HStack(alignment: .top, spacing: 16) {
                    StickCard(title: "Левый стик", stick: "Left Thumbstick", viewModel: viewModel)
                    StickCard(title: "Правый стик", stick: "Right Thumbstick", viewModel: viewModel)
                }
                .padding()
                Text("Изменения применяются сразу и сохраняются в профиль «\(viewModel.editableProfile?.name ?? "")».")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StickCard: View {
    let title: String
    let stick: String
    @ObservedObject var viewModel: AppViewModel

    private var config: Binding<StickConfig> {
        Binding(get: { viewModel.stickConfig(stick) }, set: { viewModel.setStickConfig(stick, $0) })
    }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Режим", selection: config.mode) {
                    Text("Мышь").tag(StickConfig.StickMode.mouse)
                    Text("Прокрутка").tag(StickConfig.StickMode.scroll)
                    Text("Стрелки").tag(StickConfig.StickMode.arrows)
                    Text("Выкл.").tag(StickConfig.StickMode.disabled)
                }
                .pickerStyle(.segmented)

                if config.wrappedValue.mode == .mouse {
                    sliderRow("Скорость курсора", value: config.sensitivity, range: 0.1...5.0, step: 0.1, format: "%.1f")
                }
                if config.wrappedValue.mode == .scroll {
                    sliderRow("Скорость прокрутки", value: scrollSpeed, range: 1...40, step: 1, format: "%.0f")
                }
                sliderRow("Мёртвая зона", value: config.deadzone, range: 0...0.5, step: 0.01, format: "%.2f")

                Picker("Отклик", selection: config.responseCurve.type) {
                    Text("Линейный").tag(ResponseCurveConfig.ResponseCurveType.linear)
                    Text("Плавный").tag(ResponseCurveConfig.ResponseCurveType.quadratic)
                    Text("Очень плавный").tag(ResponseCurveConfig.ResponseCurveType.cubic)
                    Text("S-кривая").tag(ResponseCurveConfig.ResponseCurveType.sCurve)
                }

                StickPreview(live: viewModel.live, stick: stick, deadzone: config.wrappedValue.deadzone)
                .frame(height: 120)
                .frame(maxWidth: .infinity)
            }
            .padding(6)
        } label: {
            Label(title, systemImage: "l.joystick").font(.headline)
        }
    }

    private var scrollSpeed: Binding<Double> {
        Binding(
            get: { config.wrappedValue.scrollSpeed ?? 5 },
            set: { config.wrappedValue.scrollSpeed = $0 }
        )
    }

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, format: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: step)
        }
    }
}

/// Shows where the stick is and how big the dead zone is.
private struct StickPreview: View {
    @ObservedObject var live: LiveInput
    let stick: String
    let deadzone: Double

    private var x: Float { live.states["\(stick) X Axis"] ?? 0 }
    private var y: Float { live.states["\(stick) Y Axis"] ?? 0 }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.4), lineWidth: 1)
                Circle()
                    .fill(Color.secondary.opacity(0.15))
                    .frame(width: size * deadzone, height: size * deadzone)
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 12, height: 12)
                    .offset(x: CGFloat(x) * radius, y: -CGFloat(y) * radius)
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Exclusions

private struct ExclusionsTab: View {
    @ObservedObject var viewModel: AppViewModel

    private var pause: Binding<PauseConfig> {
        Binding(get: { viewModel.pauseConfig }, set: { viewModel.setPauseConfig($0) })
    }

    var body: some View {
        Form {
            Section {
                Toggle("Launchpad", isOn: pause.pauseInLaunchpad)
                Toggle("Переключатель приложений (⌘-Tab)", isOn: pause.pauseInAppSwitcher)
                Toggle("Mission Control", isOn: pause.pauseInMissionControl)
            } header: {
                Text("Не мешать macOS")
            } footer: {
                Text("Пока открыто отмеченное, DivanMode на паузе и геймпадом управляет сама macOS.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if viewModel.pauseConfig.excludedBundleIDs.isEmpty {
                    Text("Пока пусто").foregroundStyle(.secondary)
                }
                ForEach(viewModel.pauseConfig.excludedBundleIDs, id: \.self) { bundleID in
                    HStack {
                        appIcon(bundleID)
                        Text(appName(bundleID))
                        Text(bundleID).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            remove(bundleID)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                HStack {
                    Menu("Добавить запущенное…") {
                        ForEach(runningApps(), id: \.bundleID) { app in
                            Button(app.name) { add(app.bundleID) }
                        }
                    }
                    .fixedSize()
                    Button("Выбрать в Программах…") { chooseApp() }
                }
            } header: {
                Text("Приложения, где DivanMode не работает")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Helpers

    private struct RunningApp { let name: String; let bundleID: String }

    private func runningApps() -> [RunningApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier,
                      !viewModel.pauseConfig.excludedBundleIDs.contains(id) else { return nil }
                return RunningApp(name: app.localizedName ?? id, bundleID: id)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func add(_ bundleID: String) {
        var config = viewModel.pauseConfig
        guard !config.excludedBundleIDs.contains(bundleID) else { return }
        config.excludedBundleIDs.append(bundleID)
        viewModel.setPauseConfig(config)
    }

    private func remove(_ bundleID: String) {
        var config = viewModel.pauseConfig
        config.excludedBundleIDs.removeAll { $0 == bundleID }
        viewModel.setPauseConfig(config)
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
        add(bundleID)
    }

    private func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private func appIcon(_ bundleID: String) -> some View {
        let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
        return Image(nsImage: icon ?? NSImage())
            .resizable()
            .frame(width: 20, height: 20)
    }
}
