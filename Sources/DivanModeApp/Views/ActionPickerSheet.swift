import SwiftUI
import AppKit
import DivanModeCore

/// Sheet for choosing what a controller button does: a recorded keyboard shortcut,
/// a mouse click or a trackpad gesture.
struct ActionPickerSheet: View {
    let element: String
    /// Shown after the button name, e.g. "удержание".
    var titleSuffix: String?
    let initial: ActionConfig?
    let onSave: (ActionConfig?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab
    @State private var selection: ActionConfig?

    enum Tab: Hashable { case keyboard, gestures }

    init(element: String, titleSuffix: String? = nil, initial: ActionConfig?, onSave: @escaping (ActionConfig?) -> Void) {
        self.element = element
        self.titleSuffix = titleSuffix
        self.initial = initial
        self.onSave = onSave
        _selection = State(initialValue: initial)
        let isPlainKey: Bool
        if case .keyPress = initial, ActionPresets.preset(for: initial) == nil { isPlainKey = true } else { isPlainKey = false }
        _tab = State(initialValue: isPlainKey || initial == nil ? .keyboard : .gestures)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            Picker("", selection: $tab) {
                Text("Клавиатура").tag(Tab.keyboard)
                Text("Мышь и жесты").tag(Tab.gestures)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Group {
                switch tab {
                case .keyboard:
                    KeyRecorder(key: Binding(
                        get: { if case .keyPress(let key) = selection { return key } else { return nil } },
                        set: { selection = $0.map { .keyPress($0) } }
                    ))
                case .gestures:
                    ScrollView {
                        PresetGrid(selection: $selection)
                            .padding(.trailing, 12)
                    }
                    .padding(.trailing, -12)
                }
            }
            .frame(height: 400, alignment: .top)

            Divider()

            HStack {
                Button(role: .destructive) {
                    onSave(nil)
                    dismiss()
                } label: {
                    Text("Ничего не делать")
                }
                .disabled(initial == nil)
                Spacer()
                Button("Отмена") { dismiss() }
                Button("Сохранить") {
                    onSave(selection)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(selection == nil || selection == initial)
            }
        }
        .padding(22)
        .frame(width: 520)
    }

    private var header: some View {
        HStack(spacing: 12) {
            ButtonGlyph(element: element)
            VStack(alignment: .leading, spacing: 2) {
                Text(ControllerNames.name(for: element) + (titleSuffix.map { " · \($0)" } ?? "")).font(.headline)
                HStack(spacing: 4) {
                    Text(ActionText.describe(initial))
                    if selection != initial {
                        Image(systemName: "arrow.right")
                        Text(ActionText.describe(selection)).foregroundStyle(Color.accentColor)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Keyboard

/// Records the next key or shortcut pressed while the sheet is open.
/// A modifier pressed and released on its own (e.g. just ⌘) is recorded as that modifier.
private struct KeyRecorder: View {
    @Binding var key: ActionConfig.KeyPressAction?
    @StateObject private var recorder = KeyEventRecorder()

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                if !recorder.heldModifiers.isEmpty {
                    Text(ActionText.symbols(recorder.heldModifiers) + "…")
                        .font(.system(size: 30, weight: .medium, design: .rounded))
                } else if let key {
                    Text(ActionText.describe(.keyPress(key)))
                        .font(.system(size: 30, weight: .medium, design: .rounded))
                } else {
                    Image(systemName: "keyboard")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                }
                Text(key == nil ? "Нажмите клавишу или сочетание клавиш" : "Нажмите другое сочетание, чтобы заменить")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 150)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            )

            Text("Работают любые клавиши, включая Esc, Tab и Enter. Сочетания, которые перехватывает macOS (⌘Tab, ⌃← и ⌃→), есть во вкладке «Мышь и жесты».")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            recorder.onRecord = { key = $0 }
            recorder.start()
        }
        .onDisappear { recorder.stop() }
    }
}

/// Local key event monitor; swallows the keys so they don't trigger buttons in the sheet.
@MainActor
private final class KeyEventRecorder: ObservableObject {
    @Published var heldModifiers: [ActionConfig.KeyPressAction.Modifier] = []
    var onRecord: ((ActionConfig.KeyPressAction) -> Void)?
    private var monitor: Any?
    private var loneModifier: UInt16?

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            // Keys DivanMode itself posts for the controller are not the user's typing.
            if event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) == Int64(getpid()) {
                return event
            }
            return MainActor.assumeIsolated { self?.handle(event) ?? event }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .keyDown:
            loneModifier = nil
            guard !event.isARepeat else { return nil }
            let modifiers = Self.modifiers(event.modifierFlags)
            onRecord?(.init(keyCode: event.keyCode, modifiers: modifiers, key: KeyNames.name(for: event.keyCode)))
            heldModifiers = []
        case .flagsChanged:
            let modifiers = Self.modifiers(event.modifierFlags)
            if modifiers.count > heldModifiers.count {
                loneModifier = modifiers.count == 1 ? event.keyCode : nil
                heldModifiers = modifiers
            } else {
                if modifiers.isEmpty, let code = loneModifier {
                    onRecord?(.init(keyCode: code, key: KeyNames.name(for: code)))
                }
                loneModifier = nil
                heldModifiers = modifiers.isEmpty ? [] : heldModifiers.filter(modifiers.contains)
            }
        default:
            break
        }
        return nil
    }

    /// In the order macOS menus show them: ⌃⌥⇧⌘.
    private static func modifiers(_ flags: NSEvent.ModifierFlags) -> [ActionConfig.KeyPressAction.Modifier] {
        var result: [ActionConfig.KeyPressAction.Modifier] = []
        if flags.contains(.control) { result.append(.control) }
        if flags.contains(.option) { result.append(.option) }
        if flags.contains(.shift) { result.append(.shift) }
        if flags.contains(.command) { result.append(.command) }
        return result
    }
}

// MARK: - Mouse and gestures

private struct PresetGrid: View {
    @Binding var selection: ActionConfig?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(ActionPresets.groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(group.presets) { preset in
                            PresetTile(preset: preset, selected: selection == preset.action) {
                                selection = preset.action
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct PresetTile: View {
    let preset: ActionPresets.Preset
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: preset.symbol)
                    .font(.system(size: 15))
                    .frame(width: 22)
                    .foregroundStyle(selected ? Color.white : Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(preset.title).font(.callout.weight(.medium))
                    if let detail = preset.detail {
                        Text(detail)
                            .font(.caption2)
                            .foregroundStyle(selected ? Color.white.opacity(0.85) : .secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor : Color.primary.opacity(hovering ? 0.09 : 0.05))
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Ready-made mouse clicks and trackpad gesture equivalents.
enum ActionPresets {
    struct Preset: Identifiable {
        var id: String { title }
        let symbol: String
        let title: String
        let detail: String?
        let action: ActionConfig
    }

    struct Group {
        let title: String
        let presets: [Preset]
    }

    private static func key(_ code: UInt16, _ name: String, _ modifiers: [ActionConfig.KeyPressAction.Modifier]) -> ActionConfig {
        .keyPress(.init(keyCode: code, modifiers: modifiers, key: name))
    }

    static let groups: [Group] = [
        Group(title: "Мышь и трекпад", presets: [
            Preset(symbol: "cursorarrow.click", title: "Клик", detail: "Нажатие на трекпад",
                   action: .mouseClick(.init(button: .left))),
            Preset(symbol: "cursorarrow.click.2", title: "Двойной клик", detail: "Два быстрых нажатия",
                   action: .mouseClick(.init(button: .left, clickCount: 2))),
            Preset(symbol: "contextualmenu.and.cursorarrow", title: "Правый клик", detail: "Клик двумя пальцами",
                   action: .mouseClick(.init(button: .right))),
            Preset(symbol: "computermouse", title: "Средний клик", detail: "Колёсико мыши",
                   action: .mouseClick(.init(button: .middle))),
        ]),
        Group(title: "Жесты", presets: [
            Preset(symbol: "rectangle.3.group", title: "Mission Control", detail: "Три пальца вверх",
                   action: .system(.missionControl)),
            Preset(symbol: "macwindow.on.rectangle", title: "Окна приложения", detail: "Три пальца вниз",
                   action: .system(.appWindows)),
            Preset(symbol: "arrow.left.square", title: "Рабочий стол слева", detail: "Три пальца вправо",
                   action: key(123, "Left Arrow", [.control])),
            Preset(symbol: "arrow.right.square", title: "Рабочий стол справа", detail: "Три пальца влево",
                   action: key(124, "Right Arrow", [.control])),
            Preset(symbol: "menubar.dock.rectangle", title: "Показать рабочий стол", detail: "Разведение пальцев",
                   action: .system(.showDesktop)),
            Preset(symbol: "square.grid.3x3", title: "Launchpad", detail: "Сведение пальцев",
                   action: .system(.launchpad)),
            Preset(symbol: "chevron.backward", title: "Назад", detail: "Два пальца вправо (⌘[)",
                   action: key(33, "[", [.command])),
            Preset(symbol: "chevron.forward", title: "Вперёд", detail: "Два пальца влево (⌘])",
                   action: key(30, "]", [.command])),
            Preset(symbol: "plus.magnifyingglass", title: "Увеличить", detail: "Разведение двумя пальцами (⌘+)",
                   action: key(24, "=", [.command])),
            Preset(symbol: "minus.magnifyingglass", title: "Уменьшить", detail: "Сведение двумя пальцами (⌘−)",
                   action: key(27, "-", [.command])),
        ]),
        Group(title: "Система", presets: [
            Preset(symbol: "magnifyingglass", title: "Spotlight", detail: "⌘Space",
                   action: key(49, "Space", [.command])),
            Preset(symbol: "dock.rectangle", title: "Показать/скрыть Dock", detail: "⌥⌘D",
                   action: key(2, "D", [.option, .command])),
            Preset(symbol: "camera.viewfinder", title: "Снимок экрана", detail: "⇧⌘5",
                   action: key(23, "5", [.shift, .command])),
            Preset(symbol: "lock", title: "Заблокировать экран", detail: "⌃⌘Q",
                   action: key(12, "Q", [.control, .command])),
            Preset(symbol: "mic", title: "Диктовка", detail: "Вкл. в Настройках → Клавиатура",
                   action: .system(.dictation)),
            Preset(symbol: "keyboard", title: "Экранная клавиатура", detail: "Печатать геймпадом",
                   action: .system(.onScreenKeyboard)),
            Preset(symbol: "display", title: "Погасить экран", detail: "Мак продолжает работать",
                   action: .system(.sleepDisplay)),
            Preset(symbol: "xmark.octagon", title: "Завершить принудительно", detail: "⌥⌘Esc",
                   action: key(53, "Escape", [.option, .command])),
        ]),
        Group(title: "Окна", presets: [
            Preset(symbol: "arrow.up.left.and.arrow.down.right", title: "Полный экран", detail: "⌃⌘F",
                   action: key(3, "F", [.control, .command])),
            Preset(symbol: "minus.square", title: "Свернуть окно", detail: "⌘M",
                   action: key(46, "M", [.command])),
            Preset(symbol: "xmark.square", title: "Закрыть окно", detail: "⌘W",
                   action: key(13, "W", [.command])),
            Preset(symbol: "power", title: "Выйти из приложения", detail: "⌘Q",
                   action: key(12, "Q", [.command])),
        ]),
        Group(title: "Звук и медиа", presets: [
            Preset(symbol: "speaker.wave.3", title: "Громче", detail: "Клавиша громкости",
                   action: .system(.volumeUp)),
            Preset(symbol: "speaker.wave.1", title: "Тише", detail: "Клавиша громкости",
                   action: .system(.volumeDown)),
            Preset(symbol: "speaker.slash", title: "Выключить звук", detail: "Клавиша Mute",
                   action: .system(.mute)),
            Preset(symbol: "playpause", title: "Пауза / воспроизведение", detail: "Музыка, видео, YouTube",
                   action: .system(.playPause)),
            Preset(symbol: "forward.end", title: "Следующий трек", detail: "Медиаклавиша",
                   action: .system(.nextTrack)),
            Preset(symbol: "backward.end", title: "Предыдущий трек", detail: "Медиаклавиша",
                   action: .system(.previousTrack)),
            Preset(symbol: "sun.max", title: "Ярче", detail: "Яркость экрана",
                   action: .system(.brightnessUp)),
            Preset(symbol: "sun.min", title: "Темнее", detail: "Яркость экрана",
                   action: .system(.brightnessDown)),
        ]),
        Group(title: "Переключение", presets: [
            Preset(symbol: "command", title: "Удерживать ⌘", detail: "Вместе с другой кнопкой — сочетание",
                   action: key(55, "Command", [])),
            Preset(symbol: "arrow.right.to.line", title: "Следующая зона", detail: "Tab",
                   action: key(48, "Tab", [])),
            Preset(symbol: "arrow.left.to.line", title: "Предыдущая зона", detail: "⇧Tab",
                   action: key(48, "Tab", [.shift])),
            Preset(symbol: "square.on.square", title: "Следующее приложение", detail: "⌘Tab",
                   action: key(48, "Tab", [.command])),
        ]),
    ]

    static func preset(for action: ActionConfig?) -> Preset? {
        guard let action else { return nil }
        for group in groups {
            if let match = group.presets.first(where: { $0.action == action }) { return match }
        }
        return nil
    }
}

// MARK: - Text

/// Human-readable Russian descriptions of actions.
enum ActionText {
    static func describe(_ action: ActionConfig?) -> String {
        guard let action else { return "Ничего" }
        if let preset = ActionPresets.preset(for: action) {
            if case .keyPress = action, let detail = preset.detail, !detail.contains("пальц") {
                return "\(preset.title) (\(detail))"
            }
            return preset.title
        }
        switch action {
        case .keyPress(let key):
            let name = key.key.map(ControllerNames.keyName) ?? KeyNames.name(for: key.keyCode) ?? "Клавиша \(key.keyCode)"
            return symbols(key.modifiers) + name
        case .mouseClick(let click):
            let base: String
            switch click.button {
            case .left: base = "Левый клик"
            case .right: base = "Правый клик"
            case .middle: base = "Средний клик"
            }
            return (click.clickCount ?? 1) > 1 ? "\(base) ×\(click.clickCount ?? 2)" : base
        case .mouseMove: return "Движение мыши"
        case .scroll: return "Прокрутка"
        case .macro(let macro): return "Макрос \(macro.name ?? "")"
        case .shell: return "Команда"
        case .profileSwitch(let name): return "Профиль «\(name)»"
        case .layerToggle(let name): return "Слой «\(name)»"
        case .system(let system): return system.rawValue
        case .none: return "Ничего"
        }
    }

    static func symbols(_ modifiers: [ActionConfig.KeyPressAction.Modifier]) -> String {
        modifiers.map { modifier -> String in
            switch modifier {
            case .command: return "⌘"
            case .option: return "⌥"
            case .control: return "⌃"
            case .shift: return "⇧"
            case .fn: return "fn "
            }
        }.joined()
    }
}

/// Names for macOS virtual key codes (ANSI layout), independent of the active input source.
enum KeyNames {
    static func name(for code: UInt16) -> String? { table[code] }

    private static let table: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
        36: "Return", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
        44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space", 50: "`", 51: "Delete",
        53: "Escape", 54: "Right Command", 55: "Command", 56: "Shift", 57: "Caps Lock",
        58: "Option", 59: "Control", 60: "Right Shift", 61: "Right Option", 62: "Right Control", 63: "Fn",
        65: "Keypad .", 67: "Keypad *", 69: "Keypad +", 71: "Clear", 75: "Keypad /",
        76: "Keypad Enter", 78: "Keypad -", 81: "Keypad =",
        82: "Keypad 0", 83: "Keypad 1", 84: "Keypad 2", 85: "Keypad 3", 86: "Keypad 4",
        87: "Keypad 5", 88: "Keypad 6", 89: "Keypad 7", 91: "Keypad 8", 92: "Keypad 9",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11",
        105: "F13", 107: "F14", 109: "F10", 111: "F12", 113: "F15",
        115: "Home", 116: "Page Up", 117: "Forward Delete", 118: "F4", 119: "End",
        120: "F2", 121: "Page Down", 122: "F1",
        123: "Left Arrow", 124: "Right Arrow", 125: "Down Arrow", 126: "Up Arrow",
    ]
}
