#if os(macOS)
import Foundation

public struct MacBackend: PlatformBackend {
    public let name = "macOS"

    public init() {}

    public func makeControllerManager(definitions: [ControllerDefinition]) -> ControllerManaging {
        ControllerManager(definitions: definitions)
    }
    public func makeKeyboard() -> KeySimulating & KeyboardOutput { KeySimulator() }
    public func makeMouse() -> MouseSimulating { MouseSimulator() }
    public func makeFocusedAppMonitor() -> FocusedAppMonitoring { FocusedAppMonitor() }
    public func makePauseMonitor() -> PauseMonitoring { PauseMonitor() }
    public func perform(_ action: ActionConfig.SystemAction) { SystemActionRunner.perform(action) }

    public func canSendInput() -> Bool { PermissionChecker.checkAccessibility(prompt: false) }

    public func beginLowLatencyActivity() -> Any? {
        ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "Translating controller input into mouse and keyboard events"
        )
    }

    public func endLowLatencyActivity(_ activity: Any) {
        guard let activity = activity as? NSObjectProtocol else { return }
        ProcessInfo.processInfo.endActivity(activity)
    }
}
#endif
