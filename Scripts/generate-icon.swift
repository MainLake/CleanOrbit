#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import ImageIO

let repoRoot = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let outputIcns = repoRoot.appendingPathComponent("Resources/AppIcon.icns")

func renderOrbitCGImage(pixels size: Int) -> CGImage? {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let inset = s * 0.085
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // 1. Fondo espacial índigo profundo estilo macOS
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.07, green: 0.10, blue: 0.24, alpha: 1.0),
        CGColor(red: 0.16, green: 0.14, blue: 0.42, alpha: 1.0)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    let center = CGPoint(x: s * 0.5, y: s * 0.5)
    let glowColors = [
        CGColor(red: 0.18, green: 0.76, blue: 0.98, alpha: 0.30),
        CGColor(red: 0.18, green: 0.76, blue: 0.98, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: s * 0.38, options: [])
    }

    // 2. Pista orbital exterior punteada
    ctx.setStrokeColor(CGColor(red: 0.40, green: 0.85, blue: 1.0, alpha: 0.32))
    ctx.setLineWidth(max(1.0, s * 0.015))
    ctx.setLineDash(phase: 0, lengths: [s * 0.03, s * 0.035])
    ctx.strokeEllipse(in: CGRect(x: s * 0.20, y: s * 0.20, width: s * 0.60, height: s * 0.60))
    ctx.setLineDash(phase: 0, lengths: [])

    // 3. Anillo orbital principal
    ctx.setLineWidth(max(2.0, s * 0.072))
    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(red: 0.16, green: 0.78, blue: 0.96, alpha: 1.0))
    ctx.addArc(center: center, radius: s * 0.23, startAngle: 0.35, endAngle: 5.55, clockwise: false)
    ctx.strokePath()

    // 4. Núcleo central esmeralda y satélite en órbita
    let coreRadius = s * 0.085
    ctx.setFillColor(CGColor(red: 0.22, green: 0.92, blue: 0.72, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: center.x - coreRadius, y: center.y - coreRadius, width: coreRadius * 2, height: coreRadius * 2))

    let satAngle: CGFloat = 0.05
    let satRadius = s * 0.042
    let satCenter = CGPoint(
        x: center.x + cos(satAngle) * (s * 0.23),
        y: center.y + sin(satAngle) * (s * 0.23)
    )
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: satCenter.x - satRadius, y: satCenter.y - satRadius, width: satRadius * 2, height: satRadius * 2))
    ctx.restoreGState()

    // Borde del squircle
    ctx.addPath(bgPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.16))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()

    return ctx.makeImage()
}

let sizes = [16, 32, 64, 128, 256, 512, 1024]
guard let destination = CGImageDestinationCreateWithURL(
    outputIcns as CFURL,
    "com.apple.icns" as CFString,
    sizes.count,
    nil
) else {
    fputs("No se pudo crear el destino ICNS\n", stderr)
    exit(1)
}

for px in sizes {
    if let img = renderOrbitCGImage(pixels: px) {
        CGImageDestinationAddImage(destination, img, nil)
    }
}

guard CGImageDestinationFinalize(destination) else {
    fputs("Error al finalizar AppIcon.icns\n", stderr)
    exit(1)
}
print("AppIcon.icns generado exitosamente en \(outputIcns.path)")
