import AppKit
import CoreGraphics
import Logging

/// Watches for situations where macOS handles the controller itself (Launchpad,
/// the ⌘-Tab switcher, Mission Control) or the frontmost app is excluded, so the
/// service can stop mapping and not fight the system's own navigation.
public final class PauseMonitor {
    public enum Reason: Equatable, CustomStringConvertible {
        case excludedApp(String)
        case launchpad
        case appSwitcher
        case missionControl

        public var description: String {
            switch self {
            case .excludedApp(let bundleID): return "app \(bundleID)"
            case .launchpad: return "Launchpad"
            case .appSwitcher: return "App Switcher"
            case .missionControl: return "Mission Control"
            }
        }
    }

    public var onChange: ((Reason?) -> Void)?
    public private(set) var reason: Reason?

    private var config: PauseConfig
    private var timer: Timer?
    private var lastOverlaySignature = ""
    private let logger = Logger(label: "com.divanmode.pause")

    public init(config: PauseConfig = PauseConfig()) {
        self.config = config
    }

    public func update(config: PauseConfig) {
        self.config = config
        evaluate()
    }

    public func start() {
        stop()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.evaluate()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        evaluate()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Private

    private func evaluate() {
        var newReason: Reason?
        if let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           config.excludedBundleIDs.contains(bundleID) {
            newReason = .excludedApp(bundleID)
        } else if let overlay = visibleDockOverlay(), isEnabled(overlay) {
            newReason = overlay
        }

        guard newReason != reason else { return }
        reason = newReason
        logger.info("Mapping \(newReason.map { "paused: \($0)" } ?? "resumed")")
        onChange?(newReason)
    }

    private func isEnabled(_ overlay: Reason) -> Bool {
        switch overlay {
        case .launchpad: return config.pauseInLaunchpad
        case .appSwitcher: return config.pauseInAppSwitcher
        case .missionControl: return config.pauseInMissionControl
        case .excludedApp: return true
        }
    }

    /// Launchpad, the ⌘-Tab switcher and Mission Control are all windows of the Dock
    /// process. Without Screen Recording permission their names come back empty, so they
    /// are told apart by window level (observed on macOS 13):
    /// 20 = the Dock bar (shows up when an auto-hidden Dock slides in) — never pause on it,
    /// 21...29 = Launchpad, 101 = Dock context menus — ignored, ≥ 1000 = ⌘-Tab switcher.
    private func visibleDockOverlay() -> Reason? {
        guard let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else { return nil }

        var found: Reason?
        var signature: [String] = []
        for window in windows where window[kCGWindowOwnerName as String] as? String == "Dock" {
            let layer = window[kCGWindowLayer as String] as? Int ?? 0
            let name = window[kCGWindowName as String] as? String ?? ""
            guard layer >= 0 else { continue }
            signature.append("'\(name)'@\(layer)")

            let lowered = name.lowercased()
            let kind: Reason?
            if lowered.contains("switcher") || layer >= 1000 {
                kind = .appSwitcher
            } else if lowered.contains("mission") || lowered.contains("expos") || lowered.contains("spaces") {
                kind = .missionControl
            } else if (21...29).contains(layer) {
                kind = .launchpad
            } else {
                kind = nil  // Dock bar, Dock menus, anything unknown
            }
            if found == nil { found = kind }
        }

        // Log what the Dock shows so window names can be checked on this macOS version.
        let joined = signature.joined(separator: ", ")
        if joined != lastOverlaySignature {
            lastOverlaySignature = joined
            if !joined.isEmpty { logger.info("Dock overlay windows: \(joined)") }
        }
        return found
    }
}
