import Foundation
import AppKit
import CoreGraphics

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output.icns>\n", stderr)
    exit(1)
}
let outIcnsPath = args[1]

func renderIcon(size: Int) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        img.unlockFocus()
        return img
    }

    let s = CGFloat(size)
    let rect = CGRect(x: 0, y: 0, width: s, height: s)
    let inset = s * 0.08
    let iconRect = rect.insetBy(dx: inset, dy: inset)
    let cornerRadius = iconRect.width * 0.225

    let clipPath = CGPath(roundedRect: iconRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.saveGState()
    ctx.addPath(clipPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // Deep obsidian base gradient
    let bgColors = [
        CGColor(red: 0.08, green: 0.09, blue: 0.16, alpha: 1.0),
        CGColor(red: 0.035, green: 0.04, blue: 0.065, alpha: 1.0)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(bgGrad, start: CGPoint(x: iconRect.minX, y: iconRect.maxY), end: CGPoint(x: iconRect.maxX, y: iconRect.minY), options: [])
    }

    // Violet sub-bass glow
    let violetGlow = [
        CGColor(red: 0.545, green: 0.36, blue: 0.965, alpha: 0.55),
        CGColor(red: 0.545, green: 0.36, blue: 0.965, alpha: 0.0)
    ] as CFArray
    if let rad1 = CGGradient(colorsSpace: colorSpace, colors: violetGlow, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            rad1,
            startCenter: CGPoint(x: s * 0.32, y: s * 0.58),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.32, y: s * 0.58),
            endRadius: s * 0.48,
            options: []
        )
    }

    // Turquoise high-air glow
    let cyanGlow = [
        CGColor(red: 0.176, green: 0.831, blue: 0.749, alpha: 0.45),
        CGColor(red: 0.176, green: 0.831, blue: 0.749, alpha: 0.0)
    ] as CFArray
    if let rad2 = CGGradient(colorsSpace: colorSpace, colors: cyanGlow, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            rad2,
            startCenter: CGPoint(x: s * 0.70, y: s * 0.40),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.70, y: s * 0.40),
            endRadius: s * 0.44,
            options: []
        )
    }

    // Subtle acoustic concentric rings
    for ringIdx in 1...2 {
        let r = iconRect.width * (0.28 + CGFloat(ringIdx) * 0.11)
        let ringRect = CGRect(x: s * 0.5 - r, y: s * 0.5 - r, width: r * 2, height: r * 2)
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: ringIdx == 1 ? 0.10 : 0.05))
        ctx.setLineWidth(max(1.0, s * 0.004))
        ctx.strokeEllipse(in: ringRect)
    }

    // 5 signature luminous SONORA harmonic wave bars
    let barHeights: [CGFloat] = [0.24, 0.46, 0.64, 0.44, 0.26]
    let barWidth = iconRect.width * 0.088
    let barSpacing = iconRect.width * 0.058
    let totalW = CGFloat(barHeights.count) * barWidth + CGFloat(barHeights.count - 1) * barSpacing
    let startX = s * 0.5 - totalW * 0.5

    let barPalette: [(CGColor, CGColor)] = [
        (CGColor(red: 0.66, green: 0.33, blue: 0.97, alpha: 1.0), CGColor(red: 0.48, green: 0.25, blue: 0.92, alpha: 1.0)),
        (CGColor(red: 0.52, green: 0.40, blue: 0.98, alpha: 1.0), CGColor(red: 0.25, green: 0.48, blue: 0.98, alpha: 1.0)),
        (CGColor(red: 0.24, green: 0.64, blue: 0.99, alpha: 1.0), CGColor(red: 0.38, green: 0.42, blue: 0.98, alpha: 1.0)),
        (CGColor(red: 0.18, green: 0.78, blue: 0.88, alpha: 1.0), CGColor(red: 0.22, green: 0.55, blue: 0.96, alpha: 1.0)),
        (CGColor(red: 0.18, green: 0.85, blue: 0.75, alpha: 1.0), CGColor(red: 0.08, green: 0.72, blue: 0.65, alpha: 1.0))
    ]

    for i in 0..<barHeights.count {
        let h = iconRect.height * barHeights[i]
        let x = startX + CGFloat(i) * (barWidth + barSpacing)
        let y = s * 0.5 - h * 0.5
        let barRect = CGRect(x: x, y: y, width: barWidth, height: h)
        let barPath = CGPath(roundedRect: barRect, cornerWidth: barWidth * 0.5, cornerHeight: barWidth * 0.5, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 0), blur: s * 0.035, color: barPalette[i].0.copy(alpha: 0.65))
        ctx.addPath(barPath)
        ctx.clip()
        if let g = CGGradient(colorsSpace: colorSpace, colors: [barPalette[i].0, barPalette[i].1] as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: x, y: y + h), end: CGPoint(x: x, y: y), options: [])
        }
        ctx.restoreGState()
    }

    // Specular liquid glass top highlight
    let topSpec = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.22),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    if let specGrad = CGGradient(colorsSpace: colorSpace, colors: topSpec, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(specGrad, start: CGPoint(x: s * 0.5, y: iconRect.maxY), end: CGPoint(x: s * 0.5, y: iconRect.maxY - iconRect.height * 0.35), options: [])
    }

    ctx.restoreGState()

    // Crisp luminous outer rim
    ctx.addPath(clipPath)
    ctx.setStrokeColor(CGColor(red: 0.62, green: 0.76, blue: 1.0, alpha: 0.35))
    ctx.setLineWidth(max(1.0, s * 0.009))
    ctx.strokePath()

    img.unlockFocus()
    return img
}

func savePNG(_ image: NSImage, to url: URL, pixelSize: Int) throws {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return }
    rep.size = NSSize(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    NSGraphicsContext.restoreGraphicsState()
    guard let pngData = rep.representation(using: .png, properties: [:]) else { return }
    try pngData.write(to: url)
}

let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("SonoraAppIcon.iconset")
try? FileManager.default.removeItem(at: tempDir)
try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

let master = renderIcon(size: 1024)
for (name, px) in specs {
    try savePNG(master, to: tempDir.appendingPathComponent(name), pixelSize: px)
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tempDir.path, "-o", outIcnsPath]
try proc.run()
proc.waitUntilExit()
try? FileManager.default.removeItem(at: tempDir)
exit(proc.terminationStatus)
