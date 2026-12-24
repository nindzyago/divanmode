import SwiftUI
import AppKit

/// Small design system shared by the settings window and the menu bar popover:
/// quiet cards, System Settings–style icon tiles, and consistent spacing.
enum Theme {
    static let corner: CGFloat = 12
    static let pagePadding: CGFloat = 28
    static let cardPadding: CGFloat = 16
    static let gap: CGFloat = 14

    static let brand = Color(red: 0.36, green: 0.40, blue: 0.98)

    static var cardFill: Color { Color(nsColor: .controlBackgroundColor) }
    static var hairline: Color { Color.primary.opacity(0.08) }
}

/// A rounded surface that groups related content.
struct Card<Content: View>: View {
    var padding: CGFloat = Theme.cardPadding
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Theme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .strokeBorder(Theme.hairline)
            )
    }
}

/// Colored rounded-square icon, like the ones in System Settings.
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(color.gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(.white)
            )
    }
}

/// Large title and one-line description at the top of a settings page.
struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 22, weight: .semibold))
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One line in a card: icon, title, optional detail and a trailing control.
struct SettingRow<Trailing: View>: View {
    let symbol: String
    let color: Color
    let title: String
    var detail: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color, size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

/// Small colored capsule with a dot, used for running / paused / needs-access states.
struct StatusPill: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.caption.weight(.medium))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.14)))
        .foregroundStyle(color)
    }
}

/// Label with the value on the right, above a slider.
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value))
                    .font(.system(.callout, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            // No `step:` on purpose: on macOS it draws a tick for every step.
            Slider(value: Binding(get: { value }, set: { value = ($0 / step).rounded() * step }), in: range)
                .controlSize(.small)
        }
    }
}

/// PlayStation-style glyph chip for a controller element, e.g. ✕ or L1.
struct ButtonGlyph: View {
    let element: String
    @ObservedObject private var labels = ControllerLabels.shared

    var body: some View {
        let info = labels.byElement[element].map { (text: $0, color: Color.secondary) } ?? ControllerNames.glyph(for: element)
        Text(info.text)
            .font(.system(size: info.text.count > 2 ? 10 : 12, weight: .bold, design: .rounded))
            .foregroundStyle(info.color)
            .frame(minWidth: 30, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(info.color.opacity(0.12))
            )
    }
}

/// What is printed on the connected gamepad's buttons, from its file in Controllers/.
/// Empty for PlayStation gamepads, whose names are the default.
final class ControllerLabels: ObservableObject {
    static let shared = ControllerLabels()
    @Published var byElement: [String: String] = [:]
}

/// Human names for GameController element names as seen on a DualShock / DualSense.
enum ControllerNames {
    static func glyph(for element: String) -> (text: String, color: Color) {
        switch element {
        case "Button A": return ("✕", Color(red: 0.36, green: 0.55, blue: 1.0))
        case "Button B": return ("○", Color(red: 0.95, green: 0.33, blue: 0.36))
        case "Button X": return ("□", Color(red: 0.88, green: 0.42, blue: 0.80))
        case "Button Y": return ("△", Color(red: 0.18, green: 0.72, blue: 0.56))
        case "Left Shoulder": return ("L1", .secondary)
        case "Right Shoulder": return ("R1", .secondary)
        case "Left Trigger": return ("L2", .secondary)
        case "Right Trigger": return ("R2", .secondary)
        case "Button Menu": return ("OPT", .secondary)
        case "Button Options": return ("SHR", .secondary)
        case "Button Home": return ("PS", .secondary)
        case "Touchpad Button": return ("TP", .secondary)
        case _ where element.hasPrefix("Touchpad "): return ("TP", .secondary)
        case "Left Thumbstick Button": return ("L3", .secondary)
        case "Right Thumbstick Button": return ("R3", .secondary)
        case "Direction Pad Up": return ("↑", .secondary)
        case "Direction Pad Down": return ("↓", .secondary)
        case "Direction Pad Left": return ("←", .secondary)
        case "Direction Pad Right": return ("→", .secondary)
        default: return (String(element.prefix(3)), .secondary)
        }
    }

    /// "DUALSHOCK 4 Wireless Controller" → "DualShock 4".
    static func controllerName(_ vendorName: String) -> String {
        let lowered = vendorName.lowercased()
        if lowered.contains("dualshock") { return "DualShock 4" }
        if lowered.contains("dualsense") { return lowered.contains("edge") ? "DualSense Edge" : "DualSense" }
        if lowered.contains("xbox") { return "Xbox Controller" }
        if lowered.contains("pro controller") { return "Switch Pro Controller" }
        return vendorName
    }

    /// Russian names for the keys used in profiles.
    static func keyName(_ key: String) -> String {
        switch key {
        case "Space": return "Пробел"
        case "Return": return "Enter"
        case "Escape": return "Esc"
        case "Tab": return "Tab"
        case "Up Arrow": return "Стрелка ↑"
        case "Down Arrow": return "Стрелка ↓"
        case "Left Arrow": return "Стрелка ←"
        case "Right Arrow": return "Стрелка →"
        case "Delete": return "⌫"
        case "Forward Delete": return "⌦"
        case "Command", "Right Command": return "⌘"
        case "Option", "Right Option": return "⌥"
        case "Control", "Right Control": return "⌃"
        case "Shift", "Right Shift": return "⇧"
        case "Page Up": return "Page Up"
        default: return key
        }
    }

    static func name(for element: String) -> String {
        if let label = ControllerLabels.shared.byElement[element] { return label }
        switch element {
        case "Button A": return "Крестик"
        case "Button B": return "Кружок"
        case "Button X": return "Квадрат"
        case "Button Y": return "Треугольник"
        case "Left Shoulder": return "L1"
        case "Right Shoulder": return "R1"
        case "Left Trigger": return "L2"
        case "Right Trigger": return "R2"
        case "Button Menu": return "Options"
        case "Button Options": return "Share"
        case "Button Home": return "PS"
        case "Touchpad Button": return "Тачпад"
        case "Touchpad pinchOut": return "Разведение пальцев"
        case "Touchpad pinchIn": return "Сведение пальцев"
        case "Touchpad swipeLeft": return "Смахивание двумя пальцами влево"
        case "Touchpad swipeRight": return "Смахивание двумя пальцами вправо"
        case "Touchpad twoFingerClick": return "Нажатие двумя пальцами"
        case "Left Thumbstick Button": return "Нажатие левого стика"
        case "Right Thumbstick Button": return "Нажатие правого стика"
        case "Direction Pad Up": return "Крестовина вверх"
        case "Direction Pad Down": return "Крестовина вниз"
        case "Direction Pad Left": return "Крестовина влево"
        case "Direction Pad Right": return "Крестовина вправо"
        default: return element
        }
    }
}
