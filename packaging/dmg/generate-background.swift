// Draws the DMG window background from layout.env, beside this file:
//
//   swift packaging/dmg/generate-background.swift
//
// Writes background@1x.png, background@2x.png and the two-resolution background.tiff.
import AppKit
import SwiftUI

let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

// MARK: - Layout

let layout: [String: String] = try String(contentsOf: folder.appending(path: "layout.env"), encoding: .utf8)
    .split(separator: "\n")
    .filter { !$0.hasPrefix("#") }
    .reduce(into: [:]) { values, line in
        let pair = line.split(separator: "=", maxSplits: 1)
        if pair.count == 2 {
            values[String(pair[0])] = pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        }
    }

func number(_ key: String) -> CGFloat {
    guard let value = layout[key].flatMap(Double.init) else { fatalError("layout.env: \(key) is missing or not a number") }
    return value
}

let width    = number("DMG_WINDOW_WIDTH")
let height   = number("DMG_WINDOW_HEIGHT")
let iconSize = number("DMG_ICON_SIZE")
let app      = CGPoint(x: number("DMG_APP_X"), y: number("DMG_APP_Y"))
let target   = CGPoint(x: number("DMG_APPLICATIONS_X"), y: number("DMG_APPLICATIONS_Y"))

// MARK: - CoCo's materials

struct Tone {
    let r, g, b: CGFloat
    init(_ hex: Int) {
        r = CGFloat(hex >> 16 & 0xFF) / 255
        g = CGFloat(hex >> 8 & 0xFF) / 255
        b = CGFloat(hex & 0xFF) / 255
    }
    func color(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: alpha) }
}

let ground  = Tone(0x050506) // ThemeGraphiteGround, dark
let surface = Tone(0x111113) // ThemeGraphiteSurface, dark
let light   = Tone(0xDCE4F5) // OnboardingLight, dark
let white   = Tone(0xFFFFFF)

/// The wells follow CoCoRadii: outer radius = inner radius + padding. The inner shape is the body
/// of a macOS app icon, 824/1024 of its canvas with a corner of 185/1024.
let wellSide   = iconSize + 8
let wellRadius = iconSize * 185 / 1024 + (wellSide - iconSize * 824 / 1024) / 2

// MARK: - Horizon

/// OnboardingHorizonShape's arc. Icons stand on it, and their names fall in the light under it:
/// Finder draws them in black over a picture, in Dark Mode too.
let sagitta: CGFloat = 24

func rise(_ x: CGFloat) -> CGFloat {
    let across = 2 * x / width - 1
    return across * across * sagitta
}

let crest = app.y + wellSide / 2 + 2 - rise(app.x)

func smooth(_ from: CGFloat, _ to: CGFloat, _ value: CGFloat) -> CGFloat {
    let t = min(max((value - from) / (to - from), 0), 1)
    return t * t * (3 - 2 * t)
}

/// Opacity of the light at a point, everything but the wells, the path and the text.
func lightOpacity(x: CGFloat, y: CGFloat, scale: CGFloat) -> CGFloat {
    let depth  = y - crest - rise(x)
    let across = (x - width / 2) / (width / 2)
    let edge   = 1 - smooth(0.54, 1.0, abs(across))

    let ambient = 0.11 * exp(-pow(depth / 120, 2) - across * across * 1.6)
    let halo    = 0.17 * exp(-pow(depth / 13, 2)) * edge
    let line    = 0.95 * min(max((0.625 - abs(depth)) * scale + 0.5, 0), 1) * edge
    // A crescent: full behind the names, thinner toward the ends of the arc.
    let reach   = 88 * pow(max(1 - across * across, 0.001), 0.9)
    let body    = depth < 0 ? 0 : 0.58 * pow(1 - smooth(0.12, 1, depth / reach), 1.5) * edge

    return 1 - (1 - ambient) * (1 - halo) * (1 - line) * (1 - body)
}

// MARK: - Drawing

func draw(scale: CGFloat) -> NSBitmapImageRep {
    let pixelsWide = Int(width * scale), pixelsHigh = Int(height * scale)
    let context = CGContext(
        data            : nil,
        width           : pixelsWide,
        height          : pixelsHigh,
        bitsPerComponent: 8,
        bytesPerRow     : pixelsWide * 4,
        space           : CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo      : CGImageAlphaInfo.noneSkipLast.rawValue
    )!

    // Ground and light, one pixel at a time to dither them: dark gradients band in 8 bits.
    let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
    var random: UInt32 = 0x436F_436F
    for row in 0..<pixelsHigh {
        let y    = (CGFloat(row) + 0.5) / scale
        let fall = smooth(0, height, y)
        for column in 0..<pixelsWide {
            let alpha = lightOpacity(x: (CGFloat(column) + 0.5) / scale, y: y, scale: scale)
            random ^= random << 13; random ^= random >> 17; random ^= random << 5
            let dither = CGFloat(random & 0xFF) / 255
            let index  = (row * pixelsWide + column) * 4
            func mix(_ top: CGFloat, _ bottom: CGFloat, _ lit: CGFloat) -> UInt8 {
                let base = top + (bottom - top) * fall
                return UInt8(min((base + (lit - base) * alpha) * 255 + dither, 255))
            }
            pixels[index]     = mix(surface.r, ground.r, light.r)
            pixels[index + 1] = mix(surface.g, ground.g, light.g)
            pixels[index + 2] = mix(surface.b, ground.b, light.b)
        }
    }

    // Points from the top left, like Finder and layout.env.
    context.translateBy(x: 0, y: CGFloat(pixelsHigh))
    context.scaleBy(x: scale, y: -scale)

    drawWell(at: app, in: context)
    drawWell(at: target, in: context)
    drawPath(in: context)
    drawInstruction(in: context)

    let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
    bitmap.size = NSSize(width: width, height: height)
    return bitmap
}

func fill(_ path: CGPath, _ tone: Tone, from: (CGPoint, CGFloat), to: (CGPoint, CGFloat), in context: CGContext) {
    let gradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors     : [tone.color(from.1), tone.color(to.1)] as CFArray,
        locations  : nil
    )!
    context.saveGState()
    context.addPath(path)
    context.clip()
    context.drawLinearGradient(gradient, start: from.0, end: to.0, options: .drawsAfterEndLocation)
    context.restoreGState()
}

/// OnboardingTileSurface at rest: a faint face and a rim lit from above.
func drawWell(at center: CGPoint, in context: CGContext) {
    let frame = CGRect(x: center.x - wellSide / 2, y: center.y - wellSide / 2, width: wellSide, height: wellSide)
    func shape(inset: CGFloat) -> CGPath {
        RoundedRectangle(cornerRadius: wellRadius - inset, style: .continuous)
            .path(in: frame.insetBy(dx: inset, dy: inset))
            .cgPath
    }
    let top = CGPoint(x: center.x, y: frame.minY), bottom = CGPoint(x: center.x, y: frame.maxY)

    fill(shape(inset: 0), white, from: (top, 0.055), to: (bottom, 0.02), in: context)
    let rim = shape(inset: 0.5).copy(strokingWithWidth: 1, lineCap: .butt, lineJoin: .round, miterLimit: 1)
    fill(rim, white, from: (top, 0.24), to: (bottom, 0.07), in: context)
}

/// A hairline on the horizon's own curve that gathers light on its way to Applications.
func drawPath(in context: CGContext) {
    let gap   = wellSide / 2 + 24
    let start = app.x + gap, end = target.x - gap
    func y(_ x: CGFloat) -> CGFloat { app.y + rise(x) - rise(end) }

    let line = CGMutablePath()
    line.move(to: CGPoint(x: start, y: y(start)))
    for x in stride(from: start, through: end, by: 1) { line.addLine(to: CGPoint(x: x, y: y(x))) }
    line.move(to: CGPoint(x: end - 4.5, y: y(end) - 4.5))
    line.addLine(to: CGPoint(x: end, y: y(end)))
    line.addLine(to: CGPoint(x: end - 4.5, y: y(end) + 4.5))

    fill(
        line.copy(strokingWithWidth: 1.25, lineCap: .round, lineJoin: .round, miterLimit: 1),
        light,
        from: (CGPoint(x: start, y: 0), 0),
        to  : (CGPoint(x: end, y: 0), 0.9),
        in  : context
    )
}

func drawInstruction(in context: CGContext) {
    let text = NSAttributedString(
        string    : "Drag to Applications",
        attributes: [
            .font           : NSFont.systemFont(ofSize: 15, weight: .medium),
            .foregroundColor: NSColor(cgColor: white.color(0.85))!,
        ]
    )
    let line = CTLineCreateWithAttributedString(text)
    let size = CTLineGetTypographicBounds(line, nil, nil, nil)
    context.textMatrix   = CGAffineTransform(scaleX: 1, y: -1)
    context.textPosition = CGPoint(x: (width - size) / 2, y: crest + 112)
    CTLineDraw(line, context)
}

// MARK: - Output

let files = [1, 2].map { folder.appending(path: "background@\($0)x.png") }
for (index, file) in files.enumerated() {
    try draw(scale: CGFloat(index + 1)).representation(using: .png, properties: [:])!.write(to: file)
}

let combine = Process()
combine.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
combine.arguments = ["-cathidpicheck"] + files.map(\.path)
    + ["-out", folder.appending(path: layout["DMG_BACKGROUND_FILE"] ?? "background.tiff").path]
try combine.run()
combine.waitUntilExit()
exit(combine.terminationStatus)
