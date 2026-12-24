import AppKit
import SwiftUI
import DivanModeCore

/// A panel that never becomes the key or main window: the app you are typing into keeps
/// focus, and the keyboard's characters land there rather than in DivanMode.
final class KeyboardPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Shows the on-screen keyboard at the bottom of the screen with the mouse cursor,
/// above every window, full-screen video included.
final class KeyboardPanelController {
    /// Share of the screen's width the keyboard takes.
    static let widthShare: CGFloat = 0.7
    static let minWidth: CGFloat = 640
    static let bottomMargin: CGFloat = 28

    private let model = KeyboardPanelModel()
    private var panel: KeyboardPanel?

    var isVisible: Bool { panel?.isVisible == true }

    /// Show, update or hide (nil) the keyboard.
    func update(_ keyboard: OnScreenKeyboard?) {
        guard let keyboard else {
            panel?.close()
            panel = nil
            return
        }
        model.keyboard = keyboard
        if !isVisible { show() }
    }

    /// A new panel every time: after a display change macOS can leave a hidden window on one
    /// desktop despite `.canJoinAllSpaces`, and a reused panel then opens where nobody sees it.
    private func show() {
        panel?.close()
        let panel = makePanel()
        self.panel = panel
        place(panel)
        panel.orderFrontRegardless()
    }

    private func makePanel() -> KeyboardPanel {
        let panel = KeyboardPanel(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 400),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar  // after isFloatingPanel, which resets the level to .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        // The controller drives it; a mouse click would only risk taking focus.
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: KeyboardView(model: model))
        return panel
    }

    /// Bottom centre of the screen that has the mouse cursor (the TV, usually).
    private func place(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let width = min(area.width - 32, max(Self.minWidth, area.width * Self.widthShare))
        let hosting = panel.contentView as? NSHostingView<KeyboardView>
        hosting?.rootView = KeyboardView(model: model, width: width - KeyboardView.padding * 2)
        let height = hosting?.fittingSize.height ?? width * 0.6
        let frame = NSRect(
            x: area.midX - width / 2,
            y: area.minY + Self.bottomMargin,
            width: width,
            height: min(height, area.height - Self.bottomMargin * 2)
        )
        panel.setFrame(frame, display: true)
    }
}
