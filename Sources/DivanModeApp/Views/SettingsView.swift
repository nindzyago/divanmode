import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DivanModeCore

/// Settings window: System Settings–style sidebar with six pages.
struct SettingsView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var page: Page? = .overview

    enum Page: String, CaseIterable, Identifiable {
        case overview, sticks, touchpad, buttons, pause, general
        var id: String { rawValue }

        var title: String {
            switch self {
            case .overview: return "Обзор"
            case .sticks: return "Стики"
            case .touchpad: return "Тачпад"
            case .buttons: return "Кнопки"
            case .pause: return "Пауза"
            case .general: return "Общие"
            }
        }

        var symbol: String {
            switch self {
            case .overview: return "gamecontroller.fill"
            case .sticks: return "l.joystick.fill"
            case .touchpad: return "hand.point.up.left.fill"
            case .buttons: return "circle.grid.cross.fill"
            case .pause: return "pause.fill"
            case .general: return "gearshape.fill"
            }
        }

        var color: Color {
            switch self {
            case .overview: return Theme.brand
            case .sticks: return .orange
            case .touchpad: return .purple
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
                    case .touchpad: TouchpadPage(viewModel: viewModel)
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
                            HStack {
                                Text("Инвертировать направление")
                                Spacer()
                                Toggle("", isOn: invertScroll).toggleStyle(.switch).labelsHidden()
                            }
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

    private var invertScroll: Binding<Bool> {
        Binding(
            get: { config.wrappedValue.invertScroll ?? false },
            set: { config.wrappedValue.invertScroll = $0 ? true : nil }
        )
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

// MARK: - Touchpad

struct TouchpadPage: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var editingClick = false
    @State private var editingGesture: GestureTarget?

    private struct GestureTarget: Identifiable {
        let kind: TouchpadGesture.Kind
        var id: String { kind.rawValue }
    }

    private static let click = "Touchpad Button"

    private var config: Binding<TouchpadConfig> {
        Binding(get: { viewModel.touchpadConfig() }, set: { viewModel.setTouchpadConfig($0) })
    }

    var body: some View {
        PageHeader(title: "Тачпад", subtitle: "Одним пальцем — точно навести курсор, двумя — прокрутка и жесты. Стик при этом тоже работает.")
        if viewModel.editableProfile == nil {
            Card { Text("Профиль не найден в ~/.config/divanmode/profiles").foregroundStyle(.secondary) }
        } else {
            Card(padding: 20) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Курсор").font(.headline)
                        Spacer()
                        Picker("", selection: config.mode) {
                            Text("Мышь").tag(TouchpadConfig.TouchpadMode.mouse)
                            Text("Выкл.").tag(TouchpadConfig.TouchpadMode.disabled)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 160)
                    }

                    HStack(alignment: .top, spacing: 24) {
                        TouchpadPreview(live: viewModel.live)
                            .frame(width: 180, height: 90)

                        VStack(alignment: .leading, spacing: 14) {
                            if config.wrappedValue.mode == .mouse {
                                LabeledSlider(title: "Скорость курсора", value: config.sensitivity, range: 0.1...3.0, step: 0.1, format: "%.1f")
                                Text("Медленнее стика, чтобы попадать в мелкие кнопки. Как на трекпаде: курсор сдвигается на столько, на сколько скользнул палец.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text("Тачпад не двигает курсор.").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if config.wrappedValue.mode == .mouse {
                Text("Жесты двумя пальцами").font(.headline).padding(.top, 4)
                Card(padding: 20) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Прокрутка")
                                Text("Как на трекпаде MacBook: курсор стоит, страница едет за пальцами")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: twoFingerScroll).toggleStyle(.switch).labelsHidden()
                        }
                        if twoFingerScroll.wrappedValue {
                            LabeledSlider(title: "Скорость прокрутки", value: scrollSpeed, range: 0.5...6.0, step: 0.1, format: "%.1f")
                            HStack {
                                Text("Инвертировать направление")
                                Spacer()
                                Toggle("", isOn: invertScroll).toggleStyle(.switch).labelsHidden()
                            }
                        }

                        Divider()
                        Group {
                            gestureRow(.pinchOut, title: "Разведение пальцев")
                            if gesture(.pinchOut).wrappedValue.enabled {
                                repeatRow(.pinchOut)
                            }
                            gestureRow(.pinchIn, title: "Сведение пальцев")
                            if gesture(.pinchIn).wrappedValue.enabled {
                                repeatRow(.pinchIn)
                            }
                            if gesture(.pinchOut).wrappedValue.enabled || gesture(.pinchIn).wrappedValue.enabled {
                                LabeledSlider(title: "Чувствительность щипка", value: pinchSensitivity, range: 0.5...2.0, step: 0.1, format: "%.1f")
                            }

                            Divider()
                            gestureRow(.swipeRight, title: "Смахивание вправо",
                                       detail: "Быстрый короткий жест; медленное движение — это прокрутка")
                            gestureRow(.swipeLeft, title: "Смахивание влево")
                        }
                    }
                }
            }

            Text("Нажатие и касание").font(.headline).padding(.top, 4)
            Card(padding: 6) {
                VStack(spacing: 0) {
                    ButtonRow(element: Self.click, title: "Нажатие одним пальцем", action: viewModel.action(for: Self.click),
                              pressed: (viewModel.live.states[Self.click] ?? 0) > 0.5) {
                        editingClick = true
                    }
                    Divider().padding(.leading, 56)
                    gestureRow(.twoFingerClick, title: "Нажатие двумя пальцами")
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                    Divider().padding(.leading, 12)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Касание вместо нажатия")
                            Text("Лёгкое касание — клик, касание двумя пальцами — как нажатие двумя")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: tapToClick).toggleStyle(.switch).labelsHidden()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
            }
        }
        Color.clear.frame(height: 0)
            .sheet(isPresented: $editingClick) {
                ActionPickerSheet(element: Self.click, initial: viewModel.action(for: Self.click)) { action in
                    viewModel.setAction(action, for: Self.click)
                }
            }
        Color.clear.frame(height: 0)
            .sheet(item: $editingGesture) { target in
                ActionPickerSheet(element: "Touchpad \(target.kind.rawValue)",
                                  initial: gesture(target.kind).wrappedValue.action) { action in
                    gesture(target.kind).wrappedValue.action = action
                }
            }
    }

    /// A gesture with its on/off switch; the action opens the same picker as buttons do.
    private func gestureRow(_ kind: TouchpadGesture.Kind, title: String, detail: String? = nil) -> some View {
        let binding = gesture(kind)
        return HStack(spacing: 12) {
            Button { editingGesture = GestureTarget(kind: kind) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).foregroundStyle(binding.wrappedValue.enabled ? .primary : .secondary)
                        if let detail {
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(ActionText.describe(binding.wrappedValue.action))
                        .foregroundStyle(binding.wrappedValue.enabled ? .secondary : .tertiary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Toggle("", isOn: binding.enabled).toggleStyle(.switch).labelsHidden()
        }
    }

    private func repeatRow(_ kind: TouchpadGesture.Kind) -> some View {
        HStack {
            Text("Повторять по ходу движения")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Toggle("", isOn: Binding(
                get: { gesture(kind).wrappedValue.repeats == true },
                set: { gesture(kind).wrappedValue.repeats = $0 ? true : false }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
        }
        .padding(.leading, 16)
        .help("Включено — для масштаба: чем дальше пальцы, тем больше шагов. Выключено — один раз за жест, например Mission Control.")
    }
}

extension TouchpadPage {
    private func gesture(_ kind: TouchpadGesture.Kind) -> Binding<TouchpadGesture> {
        Binding(
            get: { config.wrappedValue.gesture(kind) },
            set: { config.wrappedValue.setGesture($0, for: kind) }
        )
    }

    private var pinchSensitivity: Binding<Double> {
        Binding(
            get: { config.wrappedValue.pinchSensitivity ?? 1.0 },
            set: { config.wrappedValue.pinchSensitivity = $0 }
        )
    }

    private var tapToClick: Binding<Bool> {
        Binding(
            get: { config.wrappedValue.tapToClick ?? false },
            set: { config.wrappedValue.tapToClick = $0 ? true : nil }
        )
    }

    private var twoFingerScroll: Binding<Bool> {
        Binding(
            get: { config.wrappedValue.twoFingerScroll ?? true },
            set: { config.wrappedValue.twoFingerScroll = $0 ? nil : false }
        )
    }

    private var scrollSpeed: Binding<Double> {
        Binding(
            get: { config.wrappedValue.scrollSpeed ?? TouchpadConfig.defaultScrollSpeed },
            set: { config.wrappedValue.scrollSpeed = $0 }
        )
    }

    private var invertScroll: Binding<Bool> {
        Binding(
            get: { config.wrappedValue.invertScroll ?? false },
            set: { config.wrappedValue.invertScroll = $0 ? true : nil }
        )
    }
}

/// The touchpad from above, with a dot for each finger on it.
private struct TouchpadPreview: View {
    @ObservedObject var live: LiveInput

    private var fingers: [(x: Float, y: Float)] {
        ["Touchpad 1", "Touchpad 2"].compactMap { finger in
            let x = live.states["\(finger) X Axis"] ?? 0
            let y = live.states["\(finger) Y Axis"] ?? 0
            return abs(x) > 0.0001 || abs(y) > 0.0001 ? (x, y) : nil
        }
    }

    var body: some View {
        GeometryReader { geo in
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            ZStack {
                shape.fill(Color.primary.opacity(0.04))
                shape.strokeBorder(Theme.hairline)
                ForEach(Array(fingers.enumerated()), id: \.offset) { _, finger in
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 14, height: 14)
                        .shadow(color: Color.accentColor.opacity(0.5), radius: 4)
                        .offset(x: CGFloat(finger.x) * (geo.size.width / 2 - 7),
                                y: -CGFloat(finger.y) * (geo.size.height / 2 - 7))
                }
            }
        }
    }
}

// MARK: - Buttons

struct ButtonsPage: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var editing: EditTarget?

    private struct EditTarget: Identifiable {
        let element: String
        let longPress: Bool
        var id: String { element + (longPress ? "#long" : "") }
    }

    /// Every button the profile can remap, in the order they sit on a DualShock.
    /// PS is left out: holding it opens the macOS app switcher.
    /// The touchpad click lives on the Touchpad page.
    private static let elements = [
        "Button A", "Button B", "Button X", "Button Y",
        "Left Shoulder", "Right Shoulder", "Left Trigger", "Right Trigger",
        "Direction Pad Up", "Direction Pad Down", "Direction Pad Left", "Direction Pad Right",
        "Left Thumbstick Button", "Right Thumbstick Button",
        "Button Menu", "Button Options",
    ]

    var body: some View {
        PageHeader(title: "Кнопки", subtitle: "Нажмите на кнопку, чтобы назначить клавишу, клик или жест. Профиль «\(viewModel.editableProfile?.name ?? "—")».")
        if viewModel.editableProfile == nil {
            Card { Text("Профиль не найден в ~/.config/divanmode/profiles").foregroundStyle(.secondary) }
        } else {
            Card(padding: 6) {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Spacer()
                        Text("Нажатие").padding(.leading, 8).frame(width: ButtonPairRow.columnWidth, alignment: .leading)
                        Text("Удержание").padding(.leading, 8).frame(width: ButtonPairRow.columnWidth, alignment: .leading)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 2)
                    ForEach(Array(Self.elements.enumerated()), id: \.element) { index, element in
                        if index > 0 { Divider().padding(.leading, 56) }
                        ButtonPairRow(
                            element: element,
                            action: viewModel.action(for: element),
                            longPress: viewModel.longPressAction(for: element),
                            longPressAvailable: !AppViewModel.triggerElements.contains(element),
                            pressed: (viewModel.live.states[element] ?? 0) > 0.5,
                            onTapPress: { editing = EditTarget(element: element, longPress: false) },
                            onTapLongPress: { editing = EditTarget(element: element, longPress: true) }
                        )
                    }
                }
            }
            if !combos.isEmpty {
                Text("Комбинации").font(.headline).padding(.top, 4)
                Card(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(Array(combos.enumerated()), id: \.offset) { index, binding in
                            if index > 0 { Divider().padding(.leading, 12) }
                            HStack {
                                Text(comboName(binding.input))
                                Spacer()
                                Text(ActionText.describe(binding.action)).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                    }
                }
            }
            Text("Изменения применяются сразу. Удержание — дольше \(String(format: "%.2g", Double(MappingEngine.longPressMs) / 1000)) с; у кнопки с действием на удержание обычное нажатие срабатывает при отпускании. Кнопки без него работают как раньше. PS зарезервирована: удержание открывает переключатель приложений macOS.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Color.clear.frame(height: 0)
            .sheet(item: $editing) { target in
                if target.longPress {
                    ActionPickerSheet(element: target.element, titleSuffix: "удержание",
                                      initial: viewModel.longPressAction(for: target.element)) { action in
                        viewModel.setLongPressAction(action, for: target.element)
                    }
                } else {
                    ActionPickerSheet(element: target.element, initial: viewModel.action(for: target.element)) { action in
                        viewModel.setAction(action, for: target.element)
                    }
                }
            }
    }

    /// Chords, sequences and layer bindings are shown but edited in the profile editor.
    private var combos: [BindingConfig] {
        (viewModel.editableProfile?.bindings ?? []).filter { binding in
            if case .single = binding.input, binding.layer == nil { return false }
            return true
        }
    }

    private func comboName(_ input: InputSpec) -> String {
        switch input {
        case .single(let element): return ControllerNames.name(for: element)
        case .chord(let elements): return elements.map(ControllerNames.name(for:)).joined(separator: " + ")
        case .sequence(let elements, _): return elements.map(ControllerNames.name(for:)).joined(separator: " → ")
        }
    }
}

/// A button with two clickable cells: what a press does and what holding it does.
/// Highlights while that button is held on the controller.
private struct ButtonPairRow: View {
    static let columnWidth: CGFloat = 150

    let element: String
    let action: ActionConfig?
    let longPress: ActionConfig?
    let longPressAvailable: Bool
    let pressed: Bool
    let onTapPress: () -> Void
    let onTapLongPress: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ButtonGlyph(element: element)
                .padding(.trailing, 6)
            Text(ControllerNames.name(for: element))
                .lineLimit(1)
            Spacer(minLength: 8)
            ActionCell(action: action, onTap: onTapPress)
            if longPressAvailable {
                ActionCell(action: longPress, emptyText: "—", onTap: onTapLongPress)
            } else {
                Text("—")
                    .foregroundStyle(.quaternary)
                    .padding(.leading, 8)
                    .frame(width: Self.columnWidth, alignment: .leading)
                    .help("У L2 и R2 нет удержания: это аналоговые курки")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(pressed ? Color.accentColor.opacity(0.12) : Color.clear)
        )
    }
}

/// One action in a button row; click to change it.
private struct ActionCell: View {
    let action: ActionConfig?
    var emptyText: String?
    let onTap: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                Text(action == nil ? (emptyText ?? ActionText.describe(nil)) : ActionText.describe(action))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(action == nil ? .tertiary : .secondary)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(width: ButtonPairRow.columnWidth)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(hovering ? 0.06 : 0))
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(ActionText.describe(action))
    }
}

/// One clickable button row; highlights while that button is held on the controller.
private struct ButtonRow: View {
    let element: String
    var title: String?
    let action: ActionConfig?
    let pressed: Bool
    let onTap: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                ButtonGlyph(element: element)
                Text(title ?? ControllerNames.name(for: element))
                Spacer()
                Text(ActionText.describe(action))
                    .foregroundStyle(action == nil ? .tertiary : .secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(pressed ? Color.accentColor.opacity(0.12) : Color.primary.opacity(hovering ? 0.05 : 0))
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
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
                SettingRow(symbol: "folder.fill", color: .cyan, title: "Профили",
                           detail: "~/.config/divanmode/profiles") {
                    Button("Показать") { viewModel.openConfigFolder() }
                }
                Divider()
                SettingRow(symbol: "gamecontroller.fill", color: .indigo, title: "Файл геймпада",
                           detail: "Описание подключённого геймпада: поправьте и пришлите на GitHub") {
                    Button("Создать") { viewModel.createControllerFile() }
                        .disabled(viewModel.controllers.isEmpty)
                }
            }
        }

        Card {
            HStack(spacing: 14) {
                IconTile(symbol: "sofa.fill", color: Theme.brand, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text("DivanMode \(DivanModeVersion.display)").font(.headline)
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

