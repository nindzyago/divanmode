#!/usr/bin/env swift
// generate-icon.swift
// Draws the DivanMode app icon (a cozy sofa with a gamepad on the seat) and writes
// Distribution/AppIcon.icns plus a 1024 px preview at Distribution/AppIcon.png.
// Usage: swift Scripts/generate-icon.swift

import AppKit
import Foundation

let _ = NSApplication.shared

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Rounded rect in a 1024×1024 canvas with a top-left origin (y grows downwards).
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: 1024 - y - h, width: w, height: h), xRadius: r, yRadius: r)
}

func fill(_ path: NSBezierPath, _ top: NSColor, _ bottom: NSColor) {
    NSGradient(starting: top, ending: bottom)?.draw(in: path, angle: -90)
}

func shadow(_ color: NSColor, blur: CGFloat, y: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow()
    s.shadowColor = color
    s.shadowBlurRadius = blur
    s.shadowOffset = NSSize(width: 0, height: -y)
    s.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

func drawIcon() {
    // Background squircle with the standard macOS icon margin (100 px on 1024)
    let tile = box(100, 100, 824, 824, r: 185)
    shadow(rgb(0x000000, 0.35), blur: 28, y: 12) {
        fill(tile, rgb(0x6B5BFF), rgb(0x2A1F7A))
    }
    // Soft light from the top
    NSGraphicsContext.saveGraphicsState()
    tile.addClip()
    NSGradient(starting: rgb(0xFFFFFF, 0.18), ending: rgb(0xFFFFFF, 0))?
        .draw(in: box(100, 100, 824, 420, r: 0), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Floor shadow under the sofa
    rgb(0x000000, 0.22).setFill()
    NSBezierPath(ovalIn: NSRect(x: 230, y: 1024 - 790, width: 564, height: 54)).fill()

    // Legs
    for x in [300.0, 690.0] {
        fill(box(x, 700, 34, 70, r: 12), rgb(0x7A2E1E), rgb(0x5A1F14))
    }

    shadow(rgb(0x1A0F40, 0.45), blur: 22, y: 10) {
        // Backrest
        fill(box(262, 368, 500, 230, r: 70), rgb(0xFFA36B), rgb(0xF0784A))
        // Seat
        fill(box(232, 560, 560, 150, r: 52), rgb(0xFF9259), rgb(0xE3663A))
        // Armrests
        fill(box(196, 470, 132, 250, r: 62), rgb(0xFF8A52), rgb(0xD9592F))
        fill(box(696, 470, 132, 250, r: 62), rgb(0xFF8A52), rgb(0xD9592F))
    }

    // Seam between the two seat cushions and a little highlight on the backrest
    rgb(0x000000, 0.12).setFill()
    box(509, 578, 6, 112, r: 3).fill()
    rgb(0xFFFFFF, 0.22).setFill()
    box(300, 392, 424, 26, r: 13).fill()

    // Gamepad resting on the seat, slightly tilted
    NSGraphicsContext.saveGraphicsState()
    let transform = NSAffineTransform()
    transform.translateX(by: 0, yBy: -38)  // rest it on the seat cushion
    transform.translateX(by: 512, yBy: 1024 - 520)
    transform.rotate(byDegrees: 8)
    transform.translateX(by: -512, yBy: -(1024 - 520))
    transform.concat()

    shadow(rgb(0x3A1400, 0.35), blur: 16, y: 8) {
        rgb(0xFFFFFF).setFill()
        box(372, 462, 280, 112, r: 56).fill()                                       // body
        NSBezierPath(ovalIn: NSRect(x: 344, y: 1024 - 616, width: 126, height: 136)).fill() // left grip
        NSBezierPath(ovalIn: NSRect(x: 554, y: 1024 - 616, width: 126, height: 136)).fill() // right grip
    }
    // D-pad
    rgb(0x3B3470).setFill()
    box(398, 503, 54, 18, r: 6).fill()
    box(416, 485, 18, 54, r: 6).fill()
    // Face buttons in PlayStation colors
    let face: [(CGFloat, CGFloat, UInt32)] = [(602, 480, 0x2FC79A), (628, 506, 0xF2545B), (602, 532, 0x5B8CFF), (576, 506, 0xE36BD1)]
    for (x, y, color) in face {
        rgb(color).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 12, y: 1024 - y - 12, width: 24, height: 24)).fill()
    }
    // Sticks
    rgb(0x3B3470).setFill()
    NSBezierPath(ovalIn: NSRect(x: 452, y: 1024 - 584, width: 40, height: 40)).fill()
    NSBezierPath(ovalIn: NSRect(x: 532, y: 1024 - 584, width: 40, height: 40)).fill()
    NSGraphicsContext.restoreGraphicsState()
}

func render(size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let scale = CGFloat(size) / 1024
    NSAffineTransform().scaled(by: scale).concat()
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

extension NSAffineTransform {
    func scaled(by s: CGFloat) -> NSAffineTransform { scale(by: s); return self }
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let distribution = root.appendingPathComponent("Distribution")
let iconset = distribution.appendingPathComponent("AppIcon.iconset")
let fm = FileManager.default
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)

for base in [16, 32, 128, 256, 512] {
    try render(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try render(size: 1024).write(to: distribution.appendingPathComponent("AppIcon.png"))

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", distribution.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
try? fm.removeItem(at: iconset)
print(iconutil.terminationStatus == 0 ? "Wrote Distribution/AppIcon.icns and AppIcon.png" : "iconutil failed")
