#if os(macOS)
import AppKit
import ApplicationServices
import Foundation
import Logging

/// Opens the macOS features that are normally reached with trackpad gestures or special keys.
public enum SystemActionRunner {
    private static let logger = Logger(label: "com.divanmode.system")
    private static let missionControl = "/System/Applications/Mission Control.app/Contents/MacOS/Mission Control"

    public static func perform(_ action: ActionConfig.SystemAction) {
        switch action {
        // Mission Control's launcher takes the same arguments the Dock passes for each gesture.
        case .missionControl: run(missionControl, [])
        case .showDesktop: run(missionControl, ["1"])
        case .appWindows: run(missionControl, ["2"])
        case .launchpad: run("/usr/bin/open", ["-a", "Launchpad"])
        case .sleepDisplay: run("/usr/bin/pmset", ["displaysleepnow"])
        case .dictation: startDictation()
        case .onScreenKeyboard: break // handled by ActionDispatcher.onKeyboardToggle
        // Media keys from IOKit's ev_keymap.h (NX_KEYTYPE_*).
        case .volumeUp: mediaKey(0)
        case .volumeDown: mediaKey(1)
        case .brightnessUp: mediaKey(2)
        case .brightnessDown: mediaKey(3)
        case .mute: mediaKey(7)
        case .playPause: mediaKey(16)
        case .nextTrack: mediaKey(17)
        case .previousTrack: mediaKey(18)
        }
    }

    /// Posts a press and release of a keyboard media key, the way the top-row keys do,
    /// so macOS shows its volume or brightness overlay and routes playback to the current player.
    private static func mediaKey(_ key: Int) {
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: (key << 16) | (state << 8),
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    // MARK: - Dictation

    /// Presses the dictation shortcut set in System Settings → Keyboard → Dictation, so a
    /// second press stops it the same way. "Press ⌃/⌘/fn twice" shortcuts are a double tap
    /// of that modifier. If the shortcut can't be read, picks Edit → Start Dictation in the
    /// frontmost app instead.
    private static func startDictation() {
        if let modifier = dictationModifier() {
            doubleTapModifier(code: modifier.code, flag: modifier.flag)
        } else if !pressStartDictationMenuItem() {
            logger.warning("Dictation: no shortcut found and no Start Dictation menu item")
        }
    }

    /// Hot key 164 in com.apple.symbolichotkeys is Dictation; type "modifier" means
    /// "press the key twice", with the modifier's flag as the first parameter.
    private static func dictationModifier() -> (code: UInt16, flag: CGEventFlags)? {
        let hotKeys = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString,
                                                "com.apple.symbolichotkeys" as CFString) as? [String: Any]
        // Never customised: macOS 13 defaults to pressing ⌃ twice.
        guard let entry = hotKeys?["164"] as? [String: Any] else { return (59, .maskControl) }
        // A regular key combination or a disabled shortcut: use the menu item instead.
        guard (entry["enabled"] as? Int ?? 1) != 0,
              let value = entry["value"] as? [String: Any],
              value["type"] as? String == "modifier",
              let raw = (value["parameters"] as? [Any])?.first as? Int
        else { return nil }
        let flag = CGEventFlags(rawValue: UInt64(raw))
        if flag.contains(.maskCommand) { return (54, .maskCommand) }   // "Right ⌘ twice"
        if flag.contains(.maskSecondaryFn) { return (63, .maskSecondaryFn) }
        if flag.contains(.maskControl) { return (59, .maskControl) }
        if flag.contains(.maskAlternate) { return (58, .maskAlternate) }
        if flag.contains(.maskShift) { return (56, .maskShift) }
        return nil
    }

    private static func doubleTapModifier(code: UInt16, flag: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        DispatchQueue.global(qos: .userInitiated).async {
            for _ in 0..<2 {
                for down in [true, false] {
                    guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
                    event.type = .flagsChanged
                    event.flags = down ? flag : []
                    event.post(tap: .cghidEventTap)
                    usleep(40_000)
                }
            }
        }
    }

    private static let dictationTitles = ["Start Dictation", "Начать диктовку"]

    private static func pressStartDictationMenuItem() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let menuBar: AXUIElement = attribute(appElement, kAXMenuBarAttribute) else { return false }
        for topItem in children(menuBar) {
            for menu in children(topItem) {
                for item in children(menu) {
                    let title: String = attribute(item, kAXTitleAttribute) ?? ""
                    if dictationTitles.contains(where: title.hasPrefix) {
                        return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
                    }
                }
            }
        }
        return false
    }

    private static func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) ?? []
    }

    private static func run(_ path: String, _ arguments: [String]) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            do { try process.run() } catch { logger.error("System action failed: \(error)") }
        }
    }
}
#endif
