import Foundation

/// Mac virtual key codes (ANSI positions) for the characters on the on-screen keyboard.
/// Russian letters sit on the same physical keys as in the standard ЙЦУКЕН layout.
public enum KeyboardKeyCodes {
    private static let latin: [Character: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
        "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28,
        "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38,
        "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47,
        "`": 50,
    ]
    /// Characters typed with Shift on a US keyboard, and their unshifted key.
    private static let shifted: [Character: Character] = [
        "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8",
        "(": "9", ")": "0", "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\", ":": ";",
        "\"": "'", "<": ",", ">": ".", "?": "/", "~": "`",
    ]
    private static let russianRows = Array("йцукенгшщзхъфывапролджэячсмитьбюё")
    private static let latinRows = Array("qwertyuiop[]asdfghjkl;'zxcvbnm,.`")

    /// The key code, and whether Shift is down, for a character typed as itself; nil when the
    /// character has no key of its own (it still types, through its text).
    public static func physicalKey(for character: Character) -> (code: UInt16, shift: Bool)? {
        let lower = Character(character.lowercased())
        let shift = character != lower && character.isLetter
        if let code = latin[lower] { return (code, shift) }
        if let base = shifted[character], let code = latin[base] { return (code, true) }
        if let index = russianRows.firstIndex(of: lower), let code = latin[latinRows[index]] {
            return (code, shift)
        }
        return nil
    }
}
