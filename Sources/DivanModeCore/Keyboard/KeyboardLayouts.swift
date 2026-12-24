import Foundation

/// One key of the on-screen keyboard.
public enum KeyboardKey: Equatable {
    case character(String)
    case backspace, enter, shift, symbols, language, space, close
}

/// A key and its width in key units; a row is laid out left to right by these widths.
public struct KeyboardCell: Equatable {
    public let key: KeyboardKey
    public let width: Double

    public init(_ key: KeyboardKey, width: Double = 1) {
        self.key = key
        self.width = width
    }
}

public enum KeyboardLanguage: String, Codable, CaseIterable, Equatable {
    case russian = "ru"
    case english = "en"

    public var toggled: KeyboardLanguage { self == .russian ? .english : .russian }
}

/// The key grids, PlayStation style: digits on top, letters, then a row of wide function keys.
public enum KeyboardLayouts {
    public static func rows(language: KeyboardLanguage, symbols: Bool) -> [[KeyboardCell]] {
        let middle: [String]
        if symbols {
            middle = ["-/:;()₽&@\"$", "!?.,'#%+=", "*_~<>[]{}|\\"]
        } else {
            switch language {
            case .russian: middle = ["йцукенгшщзхъ", "фывапролджэ", "ячсмитьбюё,."]
            case .english: middle = ["qwertyuiop", "asdfghjkl", "zxcvbnm,.?"]
            }
        }
        var rows: [[KeyboardCell]] = []
        rows.append(characters("1234567890") + [KeyboardCell(.backspace, width: 1.5)])
        rows.append(characters(middle[0]))
        rows.append(characters(middle[1]) + [KeyboardCell(.enter, width: 1.5)])
        rows.append(characters(middle[2]))
        rows.append([
            KeyboardCell(.shift, width: 1.5),
            KeyboardCell(.symbols, width: 1.5),
            KeyboardCell(.language, width: 2),
            KeyboardCell(.space, width: 5),
            KeyboardCell(.close, width: 1.5),
        ])
        return rows
    }

    private static func characters(_ string: String) -> [KeyboardCell] {
        string.map { KeyboardCell(.character(String($0))) }
    }
}
