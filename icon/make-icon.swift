// Draws the app icon and writes AppIcon.icns and AppIcon.png next to this file. Run: swift make-icon.swift
import AppKit
import SwiftUI

let size: CGFloat = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let context = NSGraphicsContext.current!.cgContext
let rgb = CGColorSpaceCreateDeviceRGB()

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: rgb,
        components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha]
    )!
}

// Standard macOS icon shape: an 824 pt rounded square centred on a 1024 pt canvas.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = RoundedRectangle(cornerRadius: 186, style: .continuous).path(in: body).cgPath

context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
context.addPath(shape)
context.setFillColor(color(0x1B1036))
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(shape)
context.clip()

let background = CGGradient(
    colorsSpace: rgb,
    colors: [color(0x2A1B6B), color(0x6B2FD9), color(0xE0408F), color(0xFF8A5B)] as CFArray,
    locations: [0, 0.38, 0.78, 1]
)!
context.drawLinearGradient(background, start: CGPoint(x: body.minX, y: body.maxY), end: CGPoint(x: body.maxX, y: body.minY), options: [])

let glow = CGGradient(colorsSpace: rgb, colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
context.drawRadialGradient(
    glow, startCenter: CGPoint(x: 330, y: 820), startRadius: 0, endCenter: CGPoint(x: 330, y: 820), endRadius: 620, options: []
)

// Three lyric lines; the middle one is the line being sung.
func line(y: CGFloat, width: CGFloat, height: CGFloat, alpha: CGFloat, glowing: Bool = false) {
    let rect = CGRect(x: 236, y: y - height / 2, width: width, height: height)
    let path = CGPath(roundedRect: rect, cornerWidth: height / 2, cornerHeight: height / 2, transform: nil)
    context.saveGState()
    if glowing { context.setShadow(offset: .zero, blur: 46, color: color(0xFFFFFF, 0.55)) }
    context.addPath(path)
    context.setFillColor(color(0xFFFFFF, alpha))
    context.fillPath()
    context.restoreGState()
}

line(y: 690, width: 250, height: 60, alpha: 0.36)
line(y: 512, width: 552, height: 90, alpha: 1, glowing: true)
line(y: 334, width: 390, height: 60, alpha: 0.36)

// Music note beside the first line.
let symbol = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)!
    .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 200, weight: .bold))!
var noteRect = CGRect(x: 0, y: 0, width: symbol.size.width, height: symbol.size.height)
noteRect.origin = CGPoint(x: 788 - noteRect.width, y: 716 - noteRect.height / 2)
if let mask = symbol.cgImage(forProposedRect: nil, context: nil, hints: nil) {
    context.saveGState()
    context.setShadow(offset: .zero, blur: 30, color: color(0xFFFFFF, 0.35))
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.clip(to: noteRect, mask: mask)
    context.setFillColor(color(0xFFFFFF, 0.95))
    context.fill(noteRect)
    context.endTransparencyLayer()
    context.restoreGState()
}

context.restoreGState()

// Thin inner highlight along the edge.
context.addPath(RoundedRectangle(cornerRadius: 184, style: .continuous).path(in: body.insetBy(dx: 2, dy: 2)).cgPath)
context.setStrokeColor(color(0xFFFFFF, 0.16))
context.setLineWidth(4)
context.strokePath()

NSGraphicsContext.current = nil

let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let iconset = folder.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let master = NSImage(size: NSSize(width: size, height: size))
master.addRepresentation(rep)

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let scaled = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: scaled)
        NSGraphicsContext.current!.imageInterpolation = .high
        master.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.current = nil
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        let png = scaled.representation(using: .png, properties: [:])!
        try png.write(to: iconset.appendingPathComponent(name))
        // Also kept as a plain image for the README.
        if pixels == 512, scale == 2 { try png.write(to: folder.appendingPathComponent("AppIcon.png")) }
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", folder.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print(iconutil.terminationStatus == 0 ? "Wrote AppIcon.icns" : "iconutil failed")
