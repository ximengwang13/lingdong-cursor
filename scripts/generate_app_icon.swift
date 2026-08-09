#!/usr/bin/env swift

import AppKit
import CoreGraphics
import Foundation

private let canvasSize: CGFloat = 1024
private let fileManager = FileManager.default
private let rootURL = URL(fileURLWithPath: fileManager.currentDirectoryPath)
private let resourcesURL = rootURL.appendingPathComponent("Resources")
private let iconsetURL = resourcesURL.appendingPathComponent("AppIcon.iconset")
private let previewURL = resourcesURL.appendingPathComponent("AppIcon.png")
private let icnsURL = resourcesURL.appendingPathComponent("AppIcon.icns")

private struct IconImage {
    let filename: String
    let size: Int
}

private let iconImages = [
    IconImage(filename: "icon_16x16.png", size: 16),
    IconImage(filename: "icon_16x16@2x.png", size: 32),
    IconImage(filename: "icon_32x32.png", size: 32),
    IconImage(filename: "icon_32x32@2x.png", size: 64),
    IconImage(filename: "icon_128x128.png", size: 128),
    IconImage(filename: "icon_128x128@2x.png", size: 256),
    IconImage(filename: "icon_256x256.png", size: 256),
    IconImage(filename: "icon_256x256@2x.png", size: 512),
    IconImage(filename: "icon_512x512.png", size: 512),
    IconImage(filename: "icon_512x512@2x.png", size: 1024)
]

private enum IconError: Error {
    case missingBitmapContext(Int)
    case missingPNGRepresentation(Int)
    case iconutilFailed(Int32)
}

private func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    let red = CGFloat((hex >> 16) & 0xff) / 255
    let green = CGFloat((hex >> 8) & 0xff) / 255
    let blue = CGFloat(hex & 0xff) / 255
    return CGColor(red: red, green: green, blue: blue, alpha: alpha)
}

private func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

private func drawLinearGradient(
    in context: CGContext,
    colors: [CGColor],
    locations: [CGFloat],
    start: CGPoint,
    end: CGPoint
) {
    guard let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors as CFArray,
        locations: locations
    ) else {
        return
    }

    context.drawLinearGradient(gradient, start: start, end: end, options: [])
}

private func drawRadialGradient(
    in context: CGContext,
    colors: [CGColor],
    locations: [CGFloat],
    center: CGPoint,
    radius: CGFloat
) {
    guard let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors as CFArray,
        locations: locations
    ) else {
        return
    }

    context.drawRadialGradient(
        gradient,
        startCenter: center,
        startRadius: 0,
        endCenter: center,
        endRadius: radius,
        options: .drawsAfterEndLocation
    )
}

private func strokeTrail(
    in context: CGContext,
    start: CGPoint,
    control1: CGPoint,
    control2: CGPoint,
    end: CGPoint,
    width: CGFloat,
    strokeColor: CGColor
) {
    let path = CGMutablePath()
    path.move(to: start)
    path.addCurve(to: end, control1: control1, control2: control2)

    context.saveGState()
    context.addPath(path)
    context.setStrokeColor(strokeColor)
    context.setLineWidth(width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.strokePath()
    context.restoreGState()
}

private func makeCursorPath() -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 318, y: 198))
    path.addLine(to: CGPoint(x: 742, y: 602))
    path.addLine(to: CGPoint(x: 564, y: 582))
    path.addLine(to: CGPoint(x: 664, y: 810))
    path.addLine(to: CGPoint(x: 558, y: 858))
    path.addLine(to: CGPoint(x: 456, y: 628))
    path.addLine(to: CGPoint(x: 318, y: 766))
    path.closeSubpath()
    return path
}

private func drawGauge(in context: CGContext) {
    let center = CGPoint(x: 734, y: 720)
    let baseRect = CGRect(x: 594, y: 580, width: 280, height: 280)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: 18), blur: 28, color: color(0x031B24, alpha: 0.28))
    context.setFillColor(color(0x041F2B, alpha: 0.24))
    context.fillEllipse(in: baseRect)
    context.restoreGState()

    context.saveGState()
    context.setStrokeColor(color(0xF7FFFF, alpha: 0.34))
    context.setLineWidth(10)
    context.strokeEllipse(in: baseRect.insetBy(dx: 16, dy: 16))
    context.restoreGState()

    context.saveGState()
    context.setStrokeColor(color(0xBFFCF1, alpha: 0.46))
    context.setLineWidth(18)
    context.setLineCap(.round)
    context.addArc(
        center: center,
        radius: 92,
        startAngle: 2.65,
        endAngle: 5.78,
        clockwise: false
    )
    context.strokePath()
    context.restoreGState()

    context.saveGState()
    context.setStrokeColor(color(0xFFB545, alpha: 1))
    context.setLineWidth(18)
    context.setLineCap(.round)
    context.addArc(
        center: center,
        radius: 92,
        startAngle: 4.95,
        endAngle: 5.78,
        clockwise: false
    )
    context.strokePath()
    context.restoreGState()

    let needleEnd = CGPoint(x: 798, y: 668)
    context.saveGState()
    context.setStrokeColor(color(0x072433, alpha: 0.55))
    context.setLineWidth(16)
    context.setLineCap(.round)
    context.move(to: center)
    context.addLine(to: needleEnd)
    context.strokePath()
    context.restoreGState()

    context.saveGState()
    context.setStrokeColor(color(0xFFF4D7, alpha: 1))
    context.setLineWidth(8)
    context.setLineCap(.round)
    context.move(to: center)
    context.addLine(to: needleEnd)
    context.strokePath()
    context.setFillColor(color(0xFFB545, alpha: 1))
    context.fillEllipse(in: CGRect(x: needleEnd.x - 17, y: needleEnd.y - 17, width: 34, height: 34))
    context.setFillColor(color(0xF7FFFF, alpha: 1))
    context.fillEllipse(in: CGRect(x: center.x - 16, y: center.y - 16, width: 32, height: 32))
    context.restoreGState()
}

private func drawIcon(in context: CGContext) {
    let baseRect = CGRect(x: 72, y: 72, width: 880, height: 880)
    let basePath = roundedRect(baseRect, radius: 190)

    context.clear(CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize))

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: 34), blur: 48, color: color(0x02131C, alpha: 0.34))
    context.addPath(basePath)
    context.setFillColor(color(0x0B2534, alpha: 1))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(basePath)
    context.clip()
    drawLinearGradient(
        in: context,
        colors: [
            color(0x36F4DA),
            color(0x16A7C8),
            color(0x255169),
            color(0x172632)
        ],
        locations: [0, 0.32, 0.68, 1],
        start: CGPoint(x: 130, y: 88),
        end: CGPoint(x: 900, y: 958)
    )

    drawRadialGradient(
        in: context,
        colors: [
            color(0xF1FFFF, alpha: 0.36),
            color(0xF1FFFF, alpha: 0)
        ],
        locations: [0, 1],
        center: CGPoint(x: 252, y: 174),
        radius: 520
    )

    drawRadialGradient(
        in: context,
        colors: [
            color(0xFFB545, alpha: 0.18),
            color(0xFFB545, alpha: 0)
        ],
        locations: [0, 1],
        center: CGPoint(x: 802, y: 786),
        radius: 360
    )

    strokeTrail(
        in: context,
        start: CGPoint(x: 174, y: 386),
        control1: CGPoint(x: 284, y: 332),
        control2: CGPoint(x: 432, y: 350),
        end: CGPoint(x: 540, y: 418),
        width: 48,
        strokeColor: color(0xF7FFFF, alpha: 0.22)
    )
    strokeTrail(
        in: context,
        start: CGPoint(x: 150, y: 506),
        control1: CGPoint(x: 292, y: 454),
        control2: CGPoint(x: 448, y: 486),
        end: CGPoint(x: 596, y: 548),
        width: 36,
        strokeColor: color(0x98FFF0, alpha: 0.28)
    )
    strokeTrail(
        in: context,
        start: CGPoint(x: 214, y: 646),
        control1: CGPoint(x: 328, y: 614),
        control2: CGPoint(x: 446, y: 622),
        end: CGPoint(x: 566, y: 670),
        width: 24,
        strokeColor: color(0xF7FFFF, alpha: 0.18)
    )

    drawGauge(in: context)
    context.restoreGState()

    context.saveGState()
    context.addPath(basePath)
    context.setStrokeColor(color(0xFFFFFF, alpha: 0.24))
    context.setLineWidth(10)
    context.strokePath()
    context.restoreGState()

    let cursorPath = makeCursorPath()
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: 26), blur: 36, color: color(0x02141C, alpha: 0.42))
    context.addPath(cursorPath)
    context.setFillColor(color(0xF7FFFF, alpha: 1))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(cursorPath)
    context.setStrokeColor(color(0x082635, alpha: 0.36))
    context.setLineWidth(16)
    context.setLineJoin(.round)
    context.strokePath()
    context.restoreGState()

    context.saveGState()
    context.addPath(cursorPath)
    context.clip()
    drawLinearGradient(
        in: context,
        colors: [
            color(0xFFFFFF, alpha: 1),
            color(0xE7FBFF, alpha: 1)
        ],
        locations: [0, 1],
        start: CGPoint(x: 360, y: 210),
        end: CGPoint(x: 620, y: 858)
    )
    context.restoreGState()
}

private func renderPNG(size: Int) throws -> Data {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw IconError.missingBitmapContext(size)
    }

    bitmap.size = NSSize(width: size, height: size)

    guard let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap) else {
        throw IconError.missingBitmapContext(size)
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphicsContext

    let context = graphicsContext.cgContext
    context.interpolationQuality = .high
    context.setShouldAntialias(true)
    context.translateBy(x: 0, y: CGFloat(size))
    context.scaleBy(x: CGFloat(size) / canvasSize, y: -CGFloat(size) / canvasSize)
    drawIcon(in: context)

    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw IconError.missingPNGRepresentation(size)
    }

    return png
}

private func runIconutil() throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    process.arguments = [
        "-c",
        "icns",
        iconsetURL.path,
        "-o",
        icnsURL.path
    ]

    try process.run()
    process.waitUntilExit()

    if process.terminationStatus != 0 {
        throw IconError.iconutilFailed(process.terminationStatus)
    }
}

try fileManager.createDirectory(at: resourcesURL, withIntermediateDirectories: true)
try? fileManager.removeItem(at: iconsetURL)
try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

for iconImage in iconImages {
    let png = try renderPNG(size: iconImage.size)
    try png.write(to: iconsetURL.appendingPathComponent(iconImage.filename), options: .atomic)

    if iconImage.size == 1024 {
        try png.write(to: previewURL, options: .atomic)
    }
}

try runIconutil()
print("Generated \(icnsURL.path)")
