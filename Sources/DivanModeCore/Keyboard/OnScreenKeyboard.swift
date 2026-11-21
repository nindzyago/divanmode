import Foundation

/// What the keyboard asks the focused app to receive.
public enum KeyboardCommand: Hashable {
    case text(String)
    case space, backspace, enter, cursorLeft, cursorRight
    case close
}

public enum KeyboardDirection: Equatable {
    case up, down, left, right
}

/// State of the on-screen keyboard: which grid is shown, which key is highlighted, and the
/// last typed characters. Pure value logic: no timers, no events, no AppKit.
public struct OnScreenKeyboard: Equatable {
    /// How many typed characters the panel shows back.
    public static let echoLength = 32

    public private(set) var language: KeyboardLanguage
    public private(set) var symbols = false
    /// One-shot: the next letter is upper case, then it turns off.
    public private(set) var shift = false
    public private(set) var row = 1
    public private(set) var column = 0
    /// The last characters typed, for the panel to show.
    public private(set) var echo = ""

    public init(language: KeyboardLanguage = .russian) {
        self.language = language
    }

    public var rows: [[KeyboardCell]] {
        KeyboardLayouts.rows(language: language, symbols: symbols)
    }

    public var selectedKey: KeyboardKey {
        rows[row][column].key
    }

    /// What a character key prints right now (upper case with Shift).
    public func output(of character: String) -> String {
        shift ? character.uppercased() : character
    }

    // MARK: - Moving the highlight

    /// Left and right wrap within the row; up and down wrap between the top and bottom rows and
    /// land on the key under the middle of the current one.
    public mutating func move(_ direction: KeyboardDirection) {
        let grid = rows
        switch direction {
        case .left:
            column = (column - 1 + grid[row].count) % grid[row].count
        case .right:
            column = (column + 1) % grid[row].count
        case .up, .down:
            let center = Self.center(of: column, in: grid[row])
            row = (row + (direction == .down ? 1 : -1) + grid.count) % grid.count
            column = Self.column(at: center, in: grid[row])
        }
    }

    /// Middle of a key as a fraction of its row's width.
    private static func center(of column: Int, in row: [KeyboardCell]) -> Double {
        let total = row.reduce(0) { $0 + $1.width }
        let start = row.prefix(column).reduce(0) { $0 + $1.width }
        return (start + row[column].width / 2) / total
    }

    /// The key that covers a fraction of the row's width.
    private static func column(at fraction: Double, in row: [KeyboardCell]) -> Int {
        let total = row.reduce(0) { $0 + $1.width }
        var end = 0.0
        for (index, cell) in row.enumerated() {
            end += cell.width
            if fraction * total < end { return index }
        }
        return row.count - 1
    }

    // MARK: - Keys and buttons

    /// ✕ on the highlighted key.
    public mutating func activate() -> KeyboardCommand? {
        switch selectedKey {
        case .character(let character): return type(output(of: character))
        case .backspace: return backspace()
        case .enter: return enter()
        case .space: return space()
        case .shift: toggleShift(); return nil
        case .symbols: toggleSymbols(); return nil
        case .language: toggleLanguage(); return nil
        case .close: return .close
        }
    }

    public mutating func backspace() -> KeyboardCommand {
        if !echo.isEmpty { echo.removeLast() }
        return .backspace
    }

    public mutating func space() -> KeyboardCommand {
        append(" ")
        return .space
    }

    /// Return sends the line; the echo starts over.
    public mutating func enter() -> KeyboardCommand {
        echo = ""
        return .enter
    }

    /// A fresh start when the keyboard opens: empty echo, no Shift, letters. The language
    /// and the highlighted key stay.
    public mutating func startOver() {
        echo = ""
        shift = false
        if symbols { toggleSymbols() }
    }

    public mutating func toggleShift() {
        shift.toggle()
    }

    public mutating func toggleSymbols() {
        symbols.toggle()
        clampSelection()
    }

    public mutating func toggleLanguage() {
        language = language.toggled
        symbols = false
        clampSelection()
    }

    private mutating func type(_ text: String) -> KeyboardCommand {
        append(text)
        shift = false
        return .text(text)
    }

    private mutating func append(_ text: String) {
        echo += text
        if echo.count > Self.echoLength { echo.removeFirst(echo.count - Self.echoLength) }
    }

    /// Rows differ in length between grids; keep the highlight on an existing key.
    private mutating func clampSelection() {
        let grid = rows
        row = min(row, grid.count - 1)
        column = min(column, grid[row].count - 1)
    }
}
