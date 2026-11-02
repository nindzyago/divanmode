import SwiftUI
import AppKit

/// Live DualShock 4: the controller drawing with pressed buttons highlighted on top,
/// sticks shown at their current position and L2/R2 as fill bars.
/// Coordinates are pixels of the 1280×854 drawing (Resources/dualshock4.png).
struct DualShockView: View {
    let inputStates: [String: Float]

    private static let image: NSImage? = Bundle.main.url(forResource: "dualshock4", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }

    private let refW: CGFloat = 1280
    private let refH: CGFloat = 854
    private let accent = Color.accentColor

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                triggerBar("Left Trigger", label: "L2")
                Spacer()
                triggerBar("Right Trigger", label: "R2")
            }
            .padding(.horizontal, 40)

            GeometryReader { geo in
                let scale = max(min(geo.size.width / refW, geo.size.height / refH), 0.01)
                ZStack(alignment: .topLeading) {
                    drawing
                    Group {
                        pill("Left Shoulder", x: 283, y: 82, w: 150, h: 34)
                        pill("Right Shoulder", x: 997, y: 82, w: 150, h: 34)
                        pill("Button Options", x: 402, y: 154, w: 42, h: 70)
                        pill("Button Menu", x: 880, y: 154, w: 42, h: 70)
                        rect("Touchpad Button", x: 642, y: 202, w: 384, h: 210, corner: 18)
                    }
                    Group {
                        rect("Direction Pad Up", x: 273, y: 207, w: 64, h: 74, corner: 14)
                        rect("Direction Pad Down", x: 273, y: 323, w: 64, h: 74, corner: 14)
                        rect("Direction Pad Left", x: 213, y: 265, w: 74, h: 64, corner: 14)
                        rect("Direction Pad Right", x: 333, y: 265, w: 74, h: 64, corner: 14)
                    }
                    Group {
                        dot("Button Y", x: 1008, y: 180, r: 38)
                        dot("Button B", x: 1094, y: 266, r: 38)
                        dot("Button A", x: 1008, y: 352, r: 38)
                        dot("Button X", x: 921, y: 266, r: 38)
                        dot("Button Home", x: 640, y: 436, r: 32)
                    }
                    stick("Left Thumbstick", x: 455, y: 421)
                    stick("Right Thumbstick", x: 832, y: 421)
                }
                .frame(width: refW, height: refH, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: refW * scale, height: refH * scale, alignment: .topLeading)
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .aspectRatio(refW / refH, contentMode: .fit)

            Text("Рисунок: Tokyoship, CC BY 3.0, Wikimedia Commons")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Parts

    @ViewBuilder
    private var drawing: some View {
        if let image = Self.image {
            Image(nsImage: image)
                .resizable()
                .frame(width: refW, height: refH)
        } else {
            RoundedRectangle(cornerRadius: 120)
                .fill(Color.secondary.opacity(0.2))
                .frame(width: refW, height: refH)
        }
    }

    private func highlight(_ on: Bool) -> Color {
        on ? accent.opacity(0.75) : .clear
    }

    private func dot(_ element: String, x: CGFloat, y: CGFloat, r: CGFloat) -> some View {
        Circle()
            .fill(highlight(isPressed(element)))
            .frame(width: r * 2, height: r * 2)
            .position(x: x, y: y)
    }

    private func pill(_ element: String, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) -> some View {
        Capsule()
            .fill(highlight(isPressed(element)))
            .frame(width: w, height: h)
            .position(x: x, y: y)
    }

    private func rect(_ element: String, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, corner: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: corner)
            .fill(highlight(isPressed(element)))
            .frame(width: w, height: h)
            .position(x: x, y: y)
    }

    /// The stick cap follows the stick; it turns accent-colored when tilted or clicked.
    private func stick(_ prefix: String, x: CGFloat, y: CGFloat) -> some View {
        let dx = CGFloat(value("\(prefix) X Axis"))
        let dy = CGFloat(value("\(prefix) Y Axis"))
        let clicked = isPressed("\(prefix) Button")
        let tilted = abs(dx) + abs(dy) > 0.12
        return Circle()
            .fill(clicked ? accent.opacity(0.85) : (tilted ? accent.opacity(0.45) : .clear))
            .overlay(Circle().stroke(tilted || clicked ? accent : .clear, lineWidth: 6))
            .frame(width: 120, height: 120)
            .position(x: x + dx * 40, y: y - dy * 40)
    }

    private func triggerBar(_ element: String, label: String) -> some View {
        let amount = CGFloat(min(max(value(element), 0), 1))
        return HStack(spacing: 6) {
            Text(label).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2))
                Capsule().fill(accent).frame(width: 90 * amount)
            }
            .frame(width: 90, height: 8)
        }
    }

    // MARK: - State

    private func value(_ element: String) -> Float {
        inputStates[element] ?? 0
    }

    private func isPressed(_ element: String) -> Bool {
        value(element) > 0.5
    }
}
