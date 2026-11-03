import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DivanModeCore

/// Settings window: System Settings–style sidebar with five pages.
struct SettingsView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var page: Page? = .overview

    enum Page: String, CaseIterable, Identifiable {
        case overview, sticks, buttons, pause, general
        var id: String { rawValue }

        var title: String {
            switch self {
            case .overview: return "Обзор"
            case .sticks: return "Стики"
            case .buttons: return "Кнопки"
            case .pause: return "Пауза"
            case .general: return "Общие"
            }
        }

        var symbol: String {
            switch self {
            case .overview: return "gamecontroller.fill"
            case .sticks: return "l.joystick.fill"
            case .buttons: return "circle.grid.cross.fill"
            case .pause: return "pause.fill"
            case .general: return "gearshape.fill"
            }
        }

        var color: Color {
            switch self {
            case .overview: return Theme.brand
            case .sticks: return .orange
            case .buttons: return .pink
            case .pause: return .teal
            case .general: return .gray
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                ForEach(Page.allCases) { item in
                    NavigationLink(value: item) {
                        HStack(spacing: 10) {
                            IconTile(symbol: item.symbol, color: item.color, size: 22)
                            Text(item.title)
                            Spacer()
                            if item == .general && !viewModel.accessibilityGranted {
                                Circle().fill(.red).frame(width: 7, height: 7)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 240)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    switch page ?? .overview {
                    case .overview: OverviewPage(viewModel: viewModel, page: $page)
                    case .sticks: SticksPage(viewModel: viewModel)
                    case .buttons: ButtonsPage(viewModel: viewModel)
                    case .pause: PausePage(viewModel: viewModel)
                    case .general: GeneralPage(viewModel: viewModel)
                    }
                }
                .padding(Theme.pagePadding)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { viewModel.loadSettings() }
    }
}

// MARK: - Overview

struct OverviewPage: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var page: SettingsView.Page?

    var body: some View {
        PageHeader(title: "Обзор", subtitle: "Геймпад вместо мыши и клавиатуры — прямо с дивана.")

        if !viewModel.accessibilityGranted {
            AccessCallout(viewModel: viewModel)
        }

        Card {
            HStack(spacing: 14) {
                IconTile(symbol: "gamecontroller.fill", color: Theme.brand, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.controllers.first.map { ControllerNames.controllerName($0.name) } ?? "Геймпад не подключён")
                        .font(.headline)
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusPill(text: statusText, color: statusColor)
                Toggle("", isOn: Binding(get: { viewModel.isEnabled }, set: { _ in viewModel.toggle() }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
        }

        Card(padding: 20) {
            LiveControllerPanel(live: viewModel.live)
        }
    }

    private var subtitle: String {
        if viewModel.controllers.isEmpty { return "Включите геймпад: зажмите PS, он подключится по Bluetooth" }
        return "Профиль «\(viewModel.activeProfileName ?? "—")»"
    }

    private var statusText: String {
        if !viewModel.isEnabled { return "Выключен" }
        if !viewModel.accessibilityGranted { return "Нет доступа" }
        if let reason = viewModel.pauseReason { return "Пауза · \(reason)" }
        return "Работает"
    }

    private var statusColor: Color {
        if !viewModel.isEnabled || !viewModel.accessibilityGranted { return .red }
        return viewModel.pauseReason == nil ? .green : .orange
    }
}

/// Prominent call to action while the Accessibility permission is missing.
private struct AccessCallout: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: "hand.raised.fill", color: .red, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("Нужен доступ к Универсальному доступу").font(.headline)
                Text("Без него DivanMode видит геймпад, но не может двигать курсор.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Открыть настройки") { viewModel.openAccessibilitySettings() }
                .buttonStyle(.borderedProminent)
                .tint(.red)
        }
        .padding(Theme.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .fill(Color.red.opacity(0.08))
        )
    }
}

/// Only this panel redraws when the controller moves, not the whole window.
private struct LiveControllerPanel: View {
    @ObservedObject var live: LiveInput

    var body: some View {
        VStack(spacing: 16) {
            DualShockView(inputStates: live.states)
                .frame(maxHeight: 340)
            HStack(spacing: 0) {
                readout("Последняя кнопка", live.lastPressed.map(ControllerNames.name(for:)) ?? "—")
                Divider().frame(height: 28)
                readout("Левый стик", stickText("Left Thumbstick"))
                Divider().frame(height: 28)
                readout("Правый стик", stickText("Right Thumbstick"))
            }
        }
    }

    private func readout(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.callout, design: .rounded).monospacedDigit())
        }
        .frame(maxWidth: .infinity)
    }

    private func stickText(_ prefix: String) -> String {
        let x = live.states["\(prefix) X Axis"] ?? 0
        let y = live.states["\(prefix) Y Axis"] ?? 0
        return String(format: "%+.2f  %+.2f", x, y)
    }
}

// MARK: - Sticks

struct SticksPage: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        PageHeader(title: "Стики", subtitle: "Режим, скорость и мёртвая зона для каждого стика. Применяется сразу.")
        if viewModel.editableProfile == nil {
            Card { Text("Профиль не найден в ~/.config/divanmode/profiles").foregroundStyle(.secondary) }
        } else {
            StickCard(title: "Левый стик", stick: "Left Thumbstick", viewModel: viewModel)
            StickCard(title: "Правый стик", stick: "Right Thumbstick", viewModel: viewModel)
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
        Card(padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(title).font(.headline)
                    Spacer()
                    Picker("", selection: config.mode) {
                        Text("Мышь").tag(StickConfig.StickMode.mouse)
                        Text("Прокрутка").tag(StickConfig.StickMode.scroll)
                        Text("Стрелки").tag(StickConfig.StickMode.arrows)
                        Text("Выкл.").tag(StickConfig.StickMode.disabled)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 320)
                }

                HStack(alignment: .top, spacing: 24) {
                    StickPreview(live: viewModel.live, stick: stick, deadzone: config.wrappedValue.deadzone)
                        .frame(width: 128, height: 128)

                    VStack(alignment: .leading, spacing: 14) {
                        if config.wrappedValue.mode == .mouse {
                            LabeledSlider(title: "Скорость курсора", value: config.sensitivity, range: 0.1...5.0, step: 0.1, format: "%.1f")
                        }
                        if config.wrappedValue.mode == .scroll {
                            LabeledSlider(title: "Скорость прокрутки", value: scrollSpeed, range: 1...40, step: 1, format: "%.0f")
                        }
                        LabeledSlider(title: "Мёртвая зона", value: config.deadzone, range: 0...0.5, step: 0.01, format: "%.2f")
                        HStack {
                            Text("Отклик")
                            Spacer()
                            Picker("", selection: config.responseCurve.type) {
                                Text("Линейный").tag(ResponseCurveConfig.ResponseCurveType.linear)
                                Text("Плавный").tag(ResponseCurveConfig.ResponseCurveType.quadratic)
                                Text("Очень плавный").tag(ResponseCurveConfig.ResponseCurveType.cubic)
                                Text("S-кривая").tag(ResponseCurveConfig.ResponseCurveType.sCurve)
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                    }
                }
            }
        }
    }

    private var scrollSpeed: Binding<Double> {
        Binding(
            get: { config.wrappedValue.scrollSpeed ?? 5 },
            set: { config.wrappedValue.scrollSpeed = $0 }
        )
    }
}

/// Where the stick is and how big the dead zone is.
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
                Circle().fill(Color.primary.opacity(0.04))
                Circle().strokeBorder(Theme.hairline)
                Path { p in
                    p.move(to: CGPoint(x: radius, y: 8)); p.addLine(to: CGPoint(x: radius, y: size - 8))
                    p.move(to: CGPoint(x: 8, y: radius)); p.addLine(to: CGPoint(x: size - 8, y: radius))
                }
                .stroke(Theme.hairline, lineWidth: 1)
                Circle()
                    .fill(Color.accentColor.opacity(0.10))
                    .frame(width: size * deadzone, height: size * deadzone)
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 14, height: 14)
                    .shadow(color: Color.accentColor.opacity(0.5), radius: 4)
                    .offset(x: CGFloat(x) * (radius - 7), y: -CGFloat(y) * (radius - 7))
            }
            .frame(width: size, height: size)
        }
    }
}

// MARK: - Buttons

struct ButtonsPage: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        PageHeader(title: "Кнопки", subtitle: "Что делает каждая кнопка в профиле «\(viewModel.editableProfile?.name ?? "—")».")
        Card(padding: 6) {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider().padding(.leading, 56) }
                    HStack(spacing: 14) {
                        ButtonGlyph(element: row.element)
                        Text(row.name)
                        Spacer()
                        Text(row.action)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
            }
        }
        Text("Переназначить кнопки можно в редакторе профилей: меню DivanMode → «Редактор профилей».")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private struct Row { let element: String; let name: String; let action: String }

    /// Button bindings followed by the triggers, which a profile stores separately.
    private var rows: [Row] {
        guard let profile = viewModel.editableProfile else { return [] }
        var rows = profile.bindings.map {
            Row(element: inputElement($0.input), name: inputName($0.input), action: actionText($0.action))
        }
        for trigger in ["Left Trigger", "Right Trigger"] {
            guard let config = profile.triggers[trigger], config.mode != .disabled, let action = config.action else { continue }
            rows.append(Row(element: trigger, name: ControllerNames.name(for: trigger), action: actionText(action)))
        }
        return rows
    }

    private func inputElement(_ input: InputSpec) -> String {
        switch input {
        case .single(let element): return element
        case .chord(let elements), .sequence(let elements, _): return elements.first ?? ""
        }
    }

    private struct ShortcutKey: Hashable { let code: UInt16; let modifiers: Set<String> }

    /// Shortcuts the couch profile relies on, described by what they do.
    private static let knownShortcuts: [ShortcutKey: String] = [
        ShortcutKey(code: 48, modifiers: []): "Следующая зона (Tab)",
        ShortcutKey(code: 48, modifiers: ["shift"]): "Предыдущая зона (⇧Tab)",
        ShortcutKey(code: 123, modifiers: ["control"]): "Рабочий стол слева (⌃←)",
        ShortcutKey(code: 124, modifiers: ["control"]): "Рабочий стол справа (⌃→)",
    ]

    private func inputName(_ input: InputSpec) -> String {
        switch input {
        case .single(let element): return ControllerNames.name(for: element)
        case .chord(let elements): return elements.map(ControllerNames.name(for:)).joined(separator: " + ")
        case .sequence(let elements, _): return elements.map(ControllerNames.name(for:)).joined(separator: " → ")
        }
    }

    private func actionText(_ action: ActionConfig) -> String {
        switch action {
        case .keyPress(let key):
            if let known = Self.knownShortcuts[ShortcutKey(code: key.keyCode, modifiers: Set(key.modifiers.map(\.rawValue)))] {
                return known
            }
            let mods = key.modifiers.map { modifier -> String in
                switch modifier {
                case .command: return "⌘"
                case .option: return "⌥"
                case .control: return "⌃"
                case .shift: return "⇧"
                case .fn: return "fn "
                }
            }.joined()
            return mods + (key.key.map(ControllerNames.keyName) ?? "Клавиша \(key.keyCode)")
        case .mouseClick(let click):
            switch click.button {
            case .left: return "Левый клик"
            case .right: return "Правый клик"
            case .middle: return "Средний клик"
            }
        case .mouseMove: return "Движение мыши"
        case .scroll: return "Прокрутка"
        case .macro(let macro): return "Макрос \(macro.name ?? "")"
        case .shell: return "Команда"
        case .profileSwitch(let name): return "Профиль «\(name)»"
        case .layerToggle(let name): return "Слой «\(name)»"
        case .none: return "—"
        }
    }
}

// MARK: - Pause

struct PausePage: View {
    @ObservedObject var viewModel: AppViewModel

    private var pause: Binding<PauseConfig> {
        Binding(get: { viewModel.pauseConfig }, set: { viewModel.setPauseConfig($0) })
    }

    var body: some View {
        PageHeader(title: "Пауза", subtitle: "Когда DivanMode отходит в сторону и геймпадом управляет сама macOS.")

        Card {
            VStack(spacing: 14) {
                SettingRow(symbol: "square.grid.3x3.fill", color: .gray, title: "Launchpad",
                           detail: "macOS сама ходит по иконкам крестовиной") {
                    Toggle("", isOn: pause.pauseInLaunchpad).toggleStyle(.switch).labelsHidden()
                }
                Divider()
                SettingRow(symbol: "command", color: .indigo, title: "Переключатель приложений",
                           detail: "⌘-Tab и зажатая кнопка PS") {
                    Toggle("", isOn: pause.pauseInAppSwitcher).toggleStyle(.switch).labelsHidden()
                }
                Divider()
                SettingRow(symbol: "rectangle.3.group.fill", color: .blue, title: "Mission Control",
                           detail: "Выключено: там удобнее выбирать окно мышью") {
                    Toggle("", isOn: pause.pauseInMissionControl).toggleStyle(.switch).labelsHidden()
                }
            }
        }

        Text("Приложения-исключения").font(.headline).padding(.top, 4)
        Card(padding: 6) {
            VStack(spacing: 0) {
                if viewModel.pauseConfig.excludedBundleIDs.isEmpty {
                    Text("Пока нет. Добавьте игры или приложения, которые сами понимают геймпад.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                ForEach(Array(viewModel.pauseConfig.excludedBundleIDs.enumerated()), id: \.element) { index, bundleID in
                    if index > 0 { Divider().padding(.leading, 48) }
                    HStack(spacing: 12) {
                        appIcon(bundleID)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(appName(bundleID))
                            Text(bundleID).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { remove(bundleID) } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Убрать из исключений")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
        }
        HStack {
            Menu {
                ForEach(runningApps(), id: \.bundleID) { app in
                    Button(app.name) { add(app.bundleID) }
                }
            } label: {
                Label("Добавить запущенное", systemImage: "plus")
            }
            .fixedSize()
            Button("Выбрать в Программах…") { chooseApp() }
        }
    }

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
            .frame(width: 26, height: 26)
    }
}

// MARK: - General

struct GeneralPage: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        PageHeader(title: "Общие", subtitle: "Запуск, разрешения и файлы профилей.")

        Card {
            VStack(spacing: 14) {
                SettingRow(symbol: "power", color: .green, title: "Запускать при входе в систему",
                           detail: "DivanMode сам добавляет себя в Объекты входа") {
                    Toggle("", isOn: Binding(get: { viewModel.launchAtLogin }, set: { viewModel.setLaunchAtLogin($0) }))
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                Divider()
                SettingRow(symbol: "hand.raised.fill", color: viewModel.accessibilityGranted ? .blue : .red,
                           title: "Универсальный доступ",
                           detail: viewModel.accessibilityGranted ? "Разрешён" : "Нужен, чтобы двигать курсор и нажимать клавиши") {
                    if viewModel.accessibilityGranted {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
                    } else {
                        Button("Открыть") { viewModel.openAccessibilitySettings() }
                    }
                }
                Divider()
                LidModeRow(viewModel: viewModel)
                Divider()
                SettingRow(symbol: "folder.fill", color: .cyan, title: "Профили",
                           detail: "~/.config/divanmode/profiles") {
                    Button("Показать") { viewModel.openConfigFolder() }
                }
            }
        }

        Card {
            HStack(spacing: 14) {
                IconTile(symbol: "sofa.fill", color: Theme.brand, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text("DivanMode \(DivanModeVersion.current)").font(.headline)
                    Text("Основан на JoyMapKit — спасибо Orkun Manap и участникам проекта.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("Рисунок DualShock 4: Tokyoship, CC BY 3.0. Лицензия MIT.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}

/// "Don't sleep with the lid closed": a switch once the pmset rule is installed,
/// otherwise a one-time setup command to paste into Terminal.
struct LidModeRow: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var copied = false

    static var setupCommand: String {
        let script = Bundle.main.url(forResource: "allow-lid-mode", withExtension: "sh")?.path
            ?? "Scripts/allow-lid-mode.sh"
        return "bash \"\(script)\""
    }

    var body: some View {
        SettingRow(symbol: "laptopcomputer", color: .purple, title: "Не спать с закрытой крышкой",
                   detail: detail) {
            if viewModel.lidModeAvailable {
                Toggle("", isOn: Binding(get: { viewModel.lidModeOn }, set: { viewModel.setLidMode($0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            } else {
                Button(copied ? "Скопировано" : "Скопировать команду") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Self.setupCommand, forType: .string)
                    copied = true
                }
            }
        }
    }

    private var detail: String {
        if let note = viewModel.lidModeNote { return note }
        if !viewModel.lidModeAvailable {
            return "Один раз выполните команду в Терминале — она спросит пароль администратора"
        }
        return "Крышка гасит только экран. Само выключится от батареи и при выходе из DivanMode"
    }
}
