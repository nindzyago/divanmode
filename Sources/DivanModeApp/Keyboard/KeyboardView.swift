import SwiftUI
import DivanModeCore

/// What the keyboard panel draws; the panel controller replaces `keyboard` on every change.
final class KeyboardPanelModel: ObservableObject {
    @Published var keyboard = OnScreenKeyboard()
}

/// The on-screen keyboard, sized for a TV across the room: big keys, one highlighted key,
/// the last typed characters on top and the controller buttons along the bottom.
/// No animations or blur: older Macs under OpenCore have hung WindowServer before.
struct KeyboardView: View {
    static let padding: CGFloat = 18

    @ObservedObject var model: KeyboardPanelModel
    /// Width of the key block in points, from the screen the panel is on.
    var width: CGFloat = 680

    private var keyboard: OnScreenKeyboard { model.keyboard }

    var body: some View {
        VStack(spacing: 12) {
            header
            let rows = keyboard.rows
            let units = rows.map { $0.reduce(0) { $0 + $1.width } }.max() ?? 1
            let gap: CGFloat = 6
            let unit = (width - gap * CGFloat(units - 1)) / CGFloat(units)
            VStack(spacing: gap) {
                    ForEach(rows.indices, id: \.self) { row in
                        HStack(spacing: gap) {
                            ForEach(rows[row].indices, id: \.self) { column in
                                let cell = rows[row][column]
                                KeyCap(
                                    label: label(for: cell.key),
                                    selected: row == keyboard.row && column == keyboard.column,
                                    active: isActive(cell.key),
                                    function: !isCharacter(cell.key)
                                )
                                .frame(width: unit * cell.width + gap * CGFloat(cell.width - 1),
                                       height: unit * 0.78)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
            }
            .frame(width: width)
            legend
        }
        .padding(Self.padding)
        .background(
            RoundedRectangle(cornerRadius: Theme.corner * 1.5, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.corner * 1.5, style: .continuous)
                .strokeBorder(Theme.hairline)
        )
    }

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                Text(keyboard.echo.isEmpty ? " " : keyboard.echo)
                    .font(.system(size: 22, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .truncationMode(.head)
                Rectangle()
                    .fill(Theme.brand)
                    .frame(width: 2, height: 24)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.cardFill)
            )
            Text(keyboard.language == .russian ? "РУС" : "ENG")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }

    /// Two short lines, so it fits a 1024-point TV screen without wrapping words.
    private var legend: some View {
        VStack(spacing: 8) {
            HStack(spacing: 18) {
                hint(["Button A"], "нажать")
                hint(["Button X"], "стереть")
                hint(["Button Y"], "пробел")
                hint(["Button B"], "скрыть")
            }
            HStack(spacing: 18) {
                hint(["Left Shoulder", "Right Shoulder"], "курсор")
                hint(["Left Trigger"], "Shift")
                hint(["Right Trigger"], "Enter")
                hint(["Left Thumbstick Button"], "язык")
            }
        }
        .font(.system(size: 15))
        .foregroundStyle(.secondary)
    }

    private func hint(_ elements: [String], _ text: String) -> some View {
        HStack(spacing: 5) {
            ForEach(elements, id: \.self) { ButtonGlyph(element: $0) }
            Text(text).lineLimit(1).fixedSize()
        }
    }

    private func label(for key: KeyboardKey) -> String {
        switch key {
        case .character(let character): return keyboard.output(of: character)
        case .backspace: return "⌫"
        case .enter: return "⏎"
        case .shift: return "⇧"
        case .symbols:
            return keyboard.symbols ? (keyboard.language == .russian ? "АБВ" : "ABC") : "123"
        case .language: return keyboard.language == .russian ? "РУС → ENG" : "ENG → РУС"
        case .space: return "пробел"
        case .close: return "скрыть"
        }
    }

    private func isActive(_ key: KeyboardKey) -> Bool {
        (key == .shift && keyboard.shift) || (key == .symbols && keyboard.symbols)
    }

    private func isCharacter(_ key: KeyboardKey) -> Bool {
        if case .character = key { return true }
        return false
    }
}

private struct KeyCap: View {
    let label: String
    let selected: Bool
    let active: Bool
    let function: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(fill)
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(selected ? Theme.brand.opacity(0.35) : Theme.hairline, lineWidth: selected ? 4 : 1)
            )
            .overlay(
                Text(label)
                    .font(.system(size: function ? 18 : 26, weight: selected ? .bold : .medium, design: .rounded))
                    .foregroundStyle(selected ? Color.white : (function ? Color.secondary : Color.primary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 4)
            )
    }

    private var fill: Color {
        if selected { return Theme.brand }
        if active { return Theme.brand.opacity(0.22) }
        return Theme.cardFill
    }
}
