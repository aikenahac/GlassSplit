#!/usr/bin/env swift

import AppKit
import Foundation

struct DMGBackgroundRenderer {
    let size = NSSize(width: 720, height: 440)

    func render(to outputURL: URL) throws {
        let pixelsWide = Int(size.width)
        let pixelsHigh = Int(size.height)

        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: pixelsWide,
                pixelsHigh: pixelsHigh,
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
            throw RendererError.noGraphicsContext
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        defer { NSGraphicsContext.restoreGraphicsState() }

        guard let context = NSGraphicsContext.current?.cgContext else {
            throw RendererError.noGraphicsContext
        }

        drawBase(in: context)
        drawGlow(in: context)
        drawCards(in: context)
        drawArrow(in: context)
        drawText()

        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw RendererError.pngEncodingFailed
        }

        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: nil
        )
        try pngData.write(to: outputURL)
    }

    private func drawBase(in context: CGContext) {
        let bounds = CGRect(origin: .zero, size: size)
        let colors = [
            NSColor(srgbRed: 0.94, green: 0.97, blue: 0.98, alpha: 1.0).cgColor,
            NSColor(srgbRed: 0.82, green: 0.91, blue: 0.95, alpha: 1.0).cgColor,
            NSColor(srgbRed: 0.67, green: 0.83, blue: 0.90, alpha: 1.0).cgColor
        ] as CFArray

        let locations: [CGFloat] = [0.0, 0.56, 1.0]
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations)

        context.saveGState()
        context.addRect(bounds)
        context.clip()
        context.drawLinearGradient(
            gradient!,
            start: CGPoint(x: 0, y: size.height),
            end: CGPoint(x: size.width, y: 0),
            options: []
        )
        context.restoreGState()

        let floorRect = CGRect(x: 0, y: 0, width: size.width, height: 120)
        NSColor(srgbRed: 0.97, green: 0.98, blue: 0.97, alpha: 0.78).setFill()
        floorRect.fill()
    }

    private func drawGlow(in context: CGContext) {
        let glows: [(CGRect, NSColor)] = [
            (CGRect(x: 24, y: 248, width: 280, height: 160), NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.34)),
            (CGRect(x: 438, y: 42, width: 236, height: 236), NSColor(srgbRed: 0.37, green: 0.63, blue: 0.72, alpha: 0.15)),
            (CGRect(x: 520, y: 268, width: 170, height: 122), NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.18))
        ]

        for (rect, color) in glows {
            context.saveGState()
            context.setShadow(
                offset: .zero,
                blur: 48,
                color: color.cgColor
            )
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            context.restoreGState()
        }
    }

    private func drawCards(in context: CGContext) {
        let leftCard = NSRect(x: 78, y: 108, width: 214, height: 186)
        let rightCard = NSRect(x: 430, y: 108, width: 214, height: 186)

        for rect in [leftCard, rightCard] {
            let cardPath = NSBezierPath(roundedRect: rect, xRadius: 30, yRadius: 30)

            context.saveGState()
            context.setShadow(
                offset: CGSize(width: 0, height: -14),
                blur: 24,
                color: NSColor.black.withAlphaComponent(0.10).cgColor
            )
            NSColor.white.withAlphaComponent(0.34).setFill()
            cardPath.fill()
            context.restoreGState()

            NSColor.white.withAlphaComponent(0.55).setStroke()
            cardPath.lineWidth = 1.2
            cardPath.stroke()
        }

        let divider = NSBezierPath()
        divider.move(to: NSPoint(x: 356, y: 200))
        divider.line(to: NSPoint(x: 372, y: 200))
        NSColor.white.withAlphaComponent(0.55).setStroke()
        divider.lineWidth = 3
        divider.lineCapStyle = .round
        divider.stroke()
    }

    private func drawArrow(in context: CGContext) {
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -6),
            blur: 14,
            color: NSColor.black.withAlphaComponent(0.08).cgColor
        )

        let line = NSBezierPath()
        line.move(to: NSPoint(x: 320, y: 198))
        line.line(to: NSPoint(x: 402, y: 198))
        NSColor(srgbRed: 0.12, green: 0.36, blue: 0.40, alpha: 0.85).setStroke()
        line.lineWidth = 4
        line.lineCapStyle = .round
        line.stroke()

        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 392, y: 208))
        arrow.line(to: NSPoint(x: 406, y: 198))
        arrow.line(to: NSPoint(x: 392, y: 188))
        arrow.close()
        NSColor(srgbRed: 0.12, green: 0.36, blue: 0.40, alpha: 0.92).setFill()
        arrow.fill()
        context.restoreGState()
    }

    private func drawText() {
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 34, weight: .bold),
            .foregroundColor: NSColor(srgbRed: 0.08, green: 0.22, blue: 0.25, alpha: 0.92)
        ]

        let subtitleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .medium),
            .foregroundColor: NSColor(srgbRed: 0.13, green: 0.28, blue: 0.31, alpha: 0.72)
        ]

        let sectionAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor(srgbRed: 0.10, green: 0.28, blue: 0.31, alpha: 0.74)
        ]

        let footerAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor(srgbRed: 0.09, green: 0.24, blue: 0.27, alpha: 0.86)
        ]

        NSAttributedString(
            string: "GlassSplit",
            attributes: titleAttributes
        ).draw(at: NSPoint(x: 54, y: 352))

        NSAttributedString(
            string: "Split large media into smaller, playable clips.",
            attributes: subtitleAttributes
        ).draw(at: NSPoint(x: 56, y: 322))

        NSAttributedString(
            string: "APP",
            attributes: sectionAttributes
        ).draw(at: NSPoint(x: 164, y: 258))

        NSAttributedString(
            string: "APPLICATIONS",
            attributes: sectionAttributes
        ).draw(at: NSPoint(x: 472, y: 258))

        NSAttributedString(
            string: "Drag to install",
            attributes: footerAttributes
        ).draw(at: NSPoint(x: 292, y: 78))
    }
}

enum RendererError: Error {
    case noGraphicsContext
    case pngEncodingFailed
}

func main() throws {
    guard CommandLine.arguments.count == 2 else {
        fputs("Usage: render_dmg_background.swift <output.png>\n", stderr)
        throw ExitError.invalidArguments
    }

    let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
    try DMGBackgroundRenderer().render(to: outputURL)
}

enum ExitError: Int32, Error {
    case invalidArguments = 64
}

do {
    try main()
} catch let error as ExitError {
    exit(error.rawValue)
} catch {
    fputs("Failed to render DMG background: \(error)\n", stderr)
    exit(1)
}
