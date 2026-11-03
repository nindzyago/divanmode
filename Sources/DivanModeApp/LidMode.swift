import Foundation
import IOKit.ps
import os.log

private let logger = Logger(subsystem: "com.divanmode.app", category: "LidMode")

/// "Don't sleep with the lid closed" via `pmset disablesleep`.
///
/// macOS sleeps on lid close no matter what idle-sleep assertions say (caffeinate,
/// Amphetamine without its helper). `pmset -a disablesleep 1` changes that: closing the lid
/// only turns the screen off. It needs root, so Scripts/allow-lid-mode.sh installs a sudoers
/// rule for exactly these two commands, and DivanMode runs them with `sudo -n`.
enum LidMode {
    private static let pmset = "/usr/bin/pmset"

    /// Whether the sudoers rule from Scripts/allow-lid-mode.sh is installed.
    static func isAvailable() -> Bool {
        run("/usr/bin/sudo", ["-n", "-l", pmset, "-a", "disablesleep", "0"]).status == 0
    }

    /// Whether sleep is currently disabled (by DivanMode or anyone else).
    static func isOn() -> Bool {
        let output = run(pmset, ["-g"]).output
        return output.split(separator: "\n").contains { line in
            // pmset separates the key and the value with tabs
            let parts = line.split(whereSeparator: \.isWhitespace)
            return parts.first == "SleepDisabled" && parts.last == "1"
        }
    }

    /// Returns false if the command failed (for example, the rule isn't installed).
    @discardableResult
    static func set(_ on: Bool) -> Bool {
        let result = run("/usr/bin/sudo", ["-n", pmset, "-a", "disablesleep", on ? "1" : "0"])
        if result.status != 0 {
            logger.error("pmset disablesleep \(on ? 1 : 0) failed: \(result.output, privacy: .public)")
        }
        return result.status == 0
    }

    static func isOnBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? else {
            return false
        }
        return type == kIOPSBatteryPowerValue
    }

    private static func run(_ path: String, _ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
