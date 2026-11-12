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
        case homeButton
        case missionControl

        public var description: String {
            switch self {
            case .excludedApp(let bundleID): return "app \(bundleID)"
            case .launchpad: return "Launchpad"
            case .appSwitcher: return "App Switcher"
            case .homeButton: return "PS button"
            case .missionControl: return "Mission Control"
            }
        }
    }

    public var onChange: ((Reason?) -> Void)?
    public private(set) var reason: Reason?

    private var config: PauseConfig
    private var timer: Timer?
    private var lastOverlaySignature = ""
    private var lastSystemSignature = ""
    /// While the PS / Home button is held (and briefly after), macOS shows its own switcher.
    private var homeButtonPauseUntil = Date.distantPast
    private let logger = Logger(label: "com.divanmode.pause")
    /// The window list is a synchronous round trip to the window server that can take tens
    /// of milliseconds when it is busy. Asked on the main thread five times a second, it
    /// delayed the stick tick that moves the cursor, so it is queried here instead.
    private let windowQueue = DispatchQueue(label: "com.divanmode.pause.windows", qos: .utility)
    private var dockOverlay: Reason?
    private var overlayQueryInFlight = false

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
            self?.refreshOverlay()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refreshOverlay()
    }

    /// Holding PS opens macOS's app switcher, which the controller then drives itself.
    /// Pause while it is held and for a moment after release so the switch can finish.
    public func setHomeButtonHeld(_ held: Bool) {
        homeButtonPauseUntil = held ? .distantFuture : Date().addingTimeInterval(0.6)
        evaluate()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Private

    private func refreshOverlay() {
        guard !overlayQueryInFlight else { return }
        overlayQueryInFlight = true
        windowQueue.async { [weak self] in
            guard let self else { return }
            let overlay = self.visibleDockOverlay()
            DispatchQueue.main.async {
                self.overlayQueryInFlight = false
                self.dockOverlay = overlay
                self.evaluate()
            }
        }
    }

    private func evaluate() {
        var newReason: Reason?
        if let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           config.excludedBundleIDs.contains(bundleID) {
            newReason = .excludedApp(bundleID)
        } else if let overlay = dockOverlay, isEnabled(overlay) {
            newReason = overlay
        } else if Date() < homeButtonPauseUntil, isEnabled(.homeButton) {
            newReason = .homeButton
        }

        guard newReason != reason else { return }
        reason = newReason
        logger.info("Mapping \(newReason.map { "paused: \($0)" } ?? "resumed")")
        onChange?(newReason)
    }

    private func isEnabled(_ overlay: Reason) -> Bool {
        switch overlay {
        case .launchpad: return config.pauseInLaunchpad
        case .appSwitcher, .homeButton: return config.pauseInAppSwitcher
        case .missionControl: return config.pauseInMissionControl
        case .excludedApp: return true
        }
    }

    /// Log other system windows drawn above apps, to learn which process draws a given overlay.
    private func logSystemOverlays(_ windows: [[String: Any]]) {
        let ownApp = ProcessInfo.processInfo.processName
        let signature = windows.compactMap { window -> String? in
            let owner = window[kCGWindowOwnerName as String] as? String ?? "?"
            let layer = window[kCGWindowLayer as String] as? Int ?? 0
            guard layer > 25, owner != "Dock", owner != ownApp, owner != "Window Server" else { return nil }
            return "\(owner)@\(layer)"
        }.joined(separator: ", ")
        guard signature != lastSystemSignature else { return }
        lastSystemSignature = signature
        if !signature.isEmpty { logger.info("System overlay windows: \(signature)") }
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

        logSystemOverlays(windows)

        // Log what the Dock shows so window names can be checked on this macOS version.
        let joined = signature.joined(separator: ", ")
        if joined != lastOverlaySignature {
            lastOverlaySignature = joined
            if !joined.isEmpty { logger.info("Dock overlay windows: \(joined)") }
        }
        return found
    }
}
