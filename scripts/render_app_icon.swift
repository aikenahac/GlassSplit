#!/usr/bin/env swift

import AppKit
import Foundation

struct AppIconRenderer {
    private let canvas = CGSize(width: 1024, height: 1024)

    func renderAll(to appIconSetURL: URL) throws {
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

        try FileManager.default.createDirectory(
            at: appIconSetURL,
            withIntermediateDirectories: true,
            attributes: nil
        )

        for (filename, pixelSize) in specs {
            try renderIcon(
                to: appIconSetURL.appendingPathComponent(filename),
                pixelSize: pixelSize
            )
        }
    }

    private func renderIcon(to outputURL: URL, pixelSize: Int) throws {
        guard
            let bitmap = NSBitmapImageRep(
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
            ),
            let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap)
        else {
            throw RenderError.contextCreationFailed
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        defer { NSGraphicsContext.restoreGraphicsState() }

        guard let context = NSGraphicsContext.current?.cgContext else {
            throw RenderError.contextCreationFailed
        }

        context.interpolationQuality = .high
        let scale = CGFloat(pixelSize) / canvas.width
        context.scaleBy(x: scale, y: scale)

        drawBase(in: context)
        drawAmbientGlow(in: context)
        drawGlassPanels(in: context)
        drawSplitSeam(in: context)
        drawWaveBars(in: context)
        drawHighlights(in: context)

        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw RenderError.pngEncodingFailed
        }

        try pngData.write(to: outputURL)
    }

    private func drawBase(in context: CGContext) {
        let rect = CGRect(origin: .zero, size: canvas)
        let rounded = NSBezierPath(roundedRect: rect, xRadius: 230, yRadius: 230)

        context.saveGState()
        rounded.addClip()

        let colors = [
            NSColor(srgbRed: 0.06, green: 0.32, blue: 0.38, alpha: 1.0).cgColor,
            NSColor(srgbRed: 0.13, green: 0.49, blue: 0.56, alpha: 1.0).cgColor,
            NSColor(srgbRed: 0.70, green: 0.87, blue: 0.93, alpha: 1.0).cgColor
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.5, 1.0]
        let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors,
            locations: locations
        )!

        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 70, y: 1024),
            end: CGPoint(x: 954, y: 0),
            options: []
        )

        let lowerWash = NSBezierPath(rect: CGRect(x: 0, y: 0, width: 1024, height: 294))
        NSColor(srgbRed: 0.96, green: 0.98, blue: 0.99, alpha: 0.22).setFill()
        lowerWash.fill()

        context.restoreGState()

        NSColor.white.withAlphaComponent(0.17).setStroke()
        rounded.lineWidth = 18
        rounded.stroke()
    }

    private func drawAmbientGlow(in context: CGContext) {
        let glows: [(CGRect, NSColor)] = [
            (CGRect(x: 62, y: 610, width: 470, height: 280), NSColor.white.withAlphaComponent(0.18)),
            (CGRect(x: 524, y: 136, width: 330, height: 360), NSColor(srgbRed: 0.08, green: 0.28, blue: 0.34, alpha: 0.12)),
            (CGRect(x: 688, y: 696, width: 220, height: 168), NSColor.white.withAlphaComponent(0.12))
        ]

        for (rect, color) in glows {
            context.saveGState()
            context.setShadow(offset: .zero, blur: 54, color: color.cgColor)
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            context.restoreGState()
        }
    }

    private func drawGlassPanels(in context: CGContext) {
        let panels = [
            CGRect(x: 150, y: 226, width: 288, height: 512),
            CGRect(x: 586, y: 226, width: 288, height: 512)
        ]

        for rect in panels {
            let panel = NSBezierPath(roundedRect: rect, xRadius: 104, yRadius: 104)

            context.saveGState()
            context.setShadow(
                offset: CGSize(width: 0, height: -22),
                blur: 42,
                color: NSColor.black.withAlphaComponent(0.12).cgColor
            )
            NSColor.white.withAlphaComponent(0.24).setFill()
            panel.fill()
            context.restoreGState()

            context.saveGState()
            panel.addClip()
            let innerHighlight = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    NSColor.white.withAlphaComponent(0.33).cgColor,
                    NSColor.white.withAlphaComponent(0.05).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            )!
            context.drawLinearGradient(
                innerHighlight,
                start: CGPoint(x: rect.midX, y: rect.maxY),
                end: CGPoint(x: rect.midX, y: rect.minY),
                options: []
            )
            context.restoreGState()

            NSColor.white.withAlphaComponent(0.38).setStroke()
            panel.lineWidth = 8
            panel.stroke()
        }
    }

    private func drawSplitSeam(in context: CGContext) {
        let seamRect = CGRect(x: 490, y: 204, width: 44, height: 556)
        let seam = NSBezierPath(roundedRect: seamRect, xRadius: 22, yRadius: 22)

        context.saveGState()
        context.setShadow(
            offset: .zero,
            blur: 20,
            color: NSColor.white.withAlphaComponent(0.42).cgColor
        )
        let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                NSColor.white.withAlphaComponent(0.10).cgColor,
                NSColor.white.withAlphaComponent(0.82).cgColor,
                NSColor.white.withAlphaComponent(0.10).cgColor
            ] as CFArray,
            locations: [0.0, 0.5, 1.0]
        )!
        seam.addClip()
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: seamRect.minX, y: seamRect.midY),
            end: CGPoint(x: seamRect.maxX, y: seamRect.midY),
            options: []
        )
        context.restoreGState()
    }

    private func drawWaveBars(in context: CGContext) {
        let bars: [(x: CGFloat, height: CGFloat)] = [
            (264, 140),
            (348, 228),
            (432, 166),
            (592, 204),
            (676, 130),
            (760, 248)
        ]

        for bar in bars {
            let rect = CGRect(x: bar.x, y: 392, width: 52, height: bar.height)
            let pill = NSBezierPath(roundedRect: rect, xRadius: 26, yRadius: 26)

            context.saveGState()
            context.setShadow(
                offset: CGSize(width: 0, height: -8),
                blur: 16,
                color: NSColor.black.withAlphaComponent(0.10).cgColor
            )
            NSColor(srgbRed: 0.05, green: 0.22, blue: 0.27, alpha: 0.70).setFill()
            pill.fill()
            context.restoreGState()

            context.saveGState()
            pill.addClip()
            let gloss = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    NSColor.white.withAlphaComponent(0.30).cgColor,
                    NSColor.white.withAlphaComponent(0.02).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            )!
            context.drawLinearGradient(
                gloss,
                start: CGPoint(x: rect.midX, y: rect.maxY),
                end: CGPoint(x: rect.midX, y: rect.minY),
                options: []
            )
            context.restoreGState()
        }
    }

    private func drawHighlights(in context: CGContext) {
        let topHighlight = NSBezierPath()
        topHighlight.move(to: CGPoint(x: 182, y: 766))
        topHighlight.curve(
            to: CGPoint(x: 466, y: 736),
            controlPoint1: CGPoint(x: 244, y: 786),
            controlPoint2: CGPoint(x: 394, y: 774)
        )

        let bottomHighlight = NSBezierPath()
        bottomHighlight.move(to: CGPoint(x: 624, y: 290))
        bottomHighlight.curve(
            to: CGPoint(x: 812, y: 316),
            controlPoint1: CGPoint(x: 678, y: 278),
            controlPoint2: CGPoint(x: 758, y: 294)
        )

        context.saveGState()
        context.setShadow(
            offset: .zero,
            blur: 8,
            color: NSColor.white.withAlphaComponent(0.25).cgColor
        )
        NSColor.white.withAlphaComponent(0.46).setStroke()
        topHighlight.lineWidth = 12
        topHighlight.lineCapStyle = .round
        topHighlight.stroke()

        NSColor.white.withAlphaComponent(0.34).setStroke()
        bottomHighlight.lineWidth = 10
        bottomHighlight.lineCapStyle = .round
        bottomHighlight.stroke()
        context.restoreGState()
    }
}

enum RenderError: Error {
    case contextCreationFailed
    case pngEncodingFailed
}

func main() throws {
    guard CommandLine.arguments.count == 2 else {
        fputs("Usage: render_app_icon.swift <AppIcon.appiconset path>\n", stderr)
        exit(64)
    }

    let outputURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    try AppIconRenderer().renderAll(to: outputURL)
}

do {
    try main()
} catch {
    fputs("Failed to render app icon: \(error)\n", stderr)
    exit(1)
}
