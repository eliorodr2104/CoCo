// Draws the CoCo icon: the SVG layers, one Icon Composer document per variant, and the previews.
//
//   swift packaging/icon/generate-preview.swift [preview folder]
//
// The glass in the previews is Apple's: Icon Composer's own ictool renders every document.
import AppKit
import SwiftUI

let folder  = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let preview = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/private/tmp/coco-logo-preview")
let work    = FileManager.default.temporaryDirectory.appending(path: "coco-icon-\(getpid())")
let ictool  = "/Applications/Icon Composer.app/Contents/Executables/ictool"

let canvas: CGFloat = 1024

// MARK: - Geometry

func n(_ value: CGFloat) -> String {
    let rounded = (value * 1000).rounded() / 1000
    return rounded == rounded.rounded() ? String(Int(rounded)) : String(Double(rounded))
}

/// The grid. actool draws the body of a 16 px icon on 12 x 12 px, so a cell is one pixel there and
/// two at 32 px. Every position below is in cells: edges sit on half cells and thin marks on quarter
/// cells, which are whole pixels from 32 px up.
let cell = canvas / 12

func area(_ x: ClosedRange<CGFloat>, _ y: ClosedRange<CGFloat>) -> CGRect {
    CGRect(x: x.lowerBound * cell, y: y.lowerBound * cell,
           width: (x.upperBound - x.lowerBound) * cell, height: (y.upperBound - y.lowerBound) * cell)
}

/// Radius of the macOS icon mask on the 1024 canvas. Measured on ictool's own output: of all shapes, a
/// `.continuous` rounded rectangle of 266 fits best, within 1.5 units. A pure superellipse misses by 20.
let maskRadius: CGFloat = 266

/// A supercircle inside the mask, by the rule of CoCoRadii: inner radius = outer radius - padding.
struct Supercircle {
    var frame: CGRect
    var radius: CGFloat

    static let mask = Supercircle(frame: CGRect(x: 0, y: 0, width: canvas, height: canvas), radius: maskRadius)

    /// The same inset on every side, in canvas units, so the corners share their centers.
    func inset(_ p: CGFloat) -> Supercircle {
        Supercircle(frame: frame.insetBy(dx: p, dy: p), radius: radius - p)
    }

    var path: CGPath { RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: frame).cgPath }
}

/// A horizontal capsule from one cell to another, centered on `y`. `height` is in canvas units.
func pill(_ x: ClosedRange<CGFloat>, y: CGFloat, height: CGFloat) -> String {
    let r = height / 2, left = x.lowerBound * cell, right = x.upperBound * cell, middle = y * cell
    return "M\(n(left + r)) \(n(middle - r))H\(n(right - r))A\(n(r)) \(n(r)) 0 0 1 \(n(right - r)) \(n(middle + r))"
        + "H\(n(left + r))A\(n(r)) \(n(r)) 0 0 1 \(n(left + r)) \(n(middle - r))Z"
}

/// A rectangle with round corners. Everything is in canvas units.
func block(_ frame: CGRect, radius r: CGFloat) -> String {
    let (left, right, top, bottom) = (frame.minX, frame.maxX, frame.minY, frame.maxY), a = "A\(n(r)) \(n(r)) 0 0 1"
    return "M\(n(left + r)) \(n(top))H\(n(right - r))\(a) \(n(right)) \(n(top + r))V\(n(bottom - r))\(a) \(n(right - r)) \(n(bottom))"
        + "H\(n(left + r))\(a) \(n(left)) \(n(bottom - r))V\(n(top + r))\(a) \(n(left + r)) \(n(top))Z"
}

/// A four-point spark centered on a cell. `waist` is its tension: lower pulls the sides closer to the
/// center. Every side is one quadratic curve, tangent to the small round tips it joins.
func spark(x: CGFloat, y: CGFloat, reachX: CGFloat, reachY: CGFloat, waist: CGFloat, tip: CGFloat) -> String {
    // Where the line from the side's control point touches the round tip, on the axis `reach` runs along.
    func touch(reach: CGFloat, along: CGFloat, across: CGFloat) -> (along: CGFloat, across: CGFloat) {
        let center = reach - tip, dx = along - center, distance = hypot(dx, across)
        let angle = atan2(across, dx) - acos(tip / distance)
        return (center + tip * cos(angle), tip * sin(angle))
    }
    let cx = reachX * waist, cy = reachY * waist
    let top = touch(reach: reachY, along: cy, across: cx), side = touch(reach: reachX, along: cx, across: cy)
    func p(_ dx: CGFloat, _ dy: CGFloat) -> String { "\(n(x * cell + dx)) \(n(y * cell + dy))" }
    func arc(_ dx: CGFloat, _ dy: CGFloat) -> String { "A\(n(tip)) \(n(tip)) 0 0 1 \(p(dx, dy))" }
    return "M\(p(top.across, -top.along))Q\(p(cx, -cy)) \(p(side.along, -side.across))" + arc(side.along, side.across)
        + "Q\(p(cx, cy)) \(p(top.across, top.along))" + arc(-top.across, top.along)
        + "Q\(p(-cx, cy)) \(p(-side.along, side.across))" + arc(-side.along, -side.across)
        + "Q\(p(-cx, -cy)) \(p(-top.across, -top.along))" + arc(top.across, -top.along) + "Z"
}

// MARK: - Color and glass

/// Light is the default appearance, so the SVGs carry its color; the documents add the others.
struct Tone {
    var light, dark, tinted: Int
}

let bandTone  = Tone(light: 0xEBEFF6, dark: 0x2D313C, tinted: 0x484848)
let ruleTone  = Tone(light: 0xB4BDCE, dark: 0x3F4452, tinted: 0x5C5C5C)
let digitTone = Tone(light: 0x98A3B8, dark: 0x6B7385, tinted: 0x888888)
let codeTone  = Tone(light: 0x717D98, dark: 0xA3ACBF, tinted: 0xB8B8B8)
let lineTone  = Tone(light: 0x4A5570, dark: 0xDCE4F5, tinted: 0xE6E6E6) // OnboardingLight
let sparkTone  = Tone(light: 0x2C3447, dark: 0xFFFFFF, tinted: 0xFFFFFF)

let backdrop = (light: [0xEEF1F6, 0xB3BBCB], dark: [0x26272C, 0x08080A])

func hex(_ value: Int) -> String { "#" + String(format: "%06X", value) }

func composer(_ hex: Int) -> String {
    "srgb:" + [16, 8, 0].map { String(format: "%.5f", Double(hex >> $0 & 0xFF) / 255) }.joined(separator: ",") + ",1.00000"
}

struct Layer {
    var file: String
    var tone: Tone
    var path: String
    /// Flat layers color the glass under them without an edge of their own.
    var glass = true

    var svg: String {
        """
        <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
          <path fill="\(hex(tone.light))" d="\(path)"/>
        </svg>

        """
    }

    func json(forcedDark: Bool) -> [String: Any] {
        [
            "name": file, "image-name": "\(file).svg", "glass": glass,
            "fill-specializations": [
                ["value": ["solid": composer(forcedDark ? tone.dark : tone.light)]],
                ["appearance": "dark", "value": ["solid": composer(tone.dark)]],
                ["appearance": "tinted", "value": ["solid": composer(tone.tinted)]],
            ],
        ]
    }
}

/// One plane of glass. Icon Composer moves, lights and shades its layers together.
struct Plane {
    var translucency, shadow: Double
    var specular: Bool
    var layers: [Layer]

    func json(forcedDark: Bool) -> [String: Any] {
        [
            "layers": layers.reversed().map { $0.json(forcedDark: forcedDark) },
            "lighting": "individual",
            "specular": specular,
            "shadow": ["kind": "neutral", "opacity": shadow] as [String: Any],
            "translucency": ["enabled": translucency > 0, "value": translucency] as [String: Any],
        ]
    }
}

// MARK: - Variants

struct Variant {
    var id, name, note: String
    /// The room the editor fills exactly. It is not drawn.
    var cage: Supercircle
    /// From the back to the front. The guides are the active band and the divider, if any.
    var guides, code, active, sparks: Plane

    var planes: [Plane] { [guides, code, active, sparks].filter { !$0.layers.isEmpty } }
    var layers: [Layer] { planes.flatMap(\.layers) }

    /// Numbers the files from the back to the front.
    var numbered: Variant {
        var copy = self, count = 0
        for plane in [\Variant.guides, \.code, \.active, \.sparks] {
            for index in copy[keyPath: plane].layers.indices {
                count += 1
                copy[keyPath: plane].layers[index].file = String(format: "%02d-", count) + copy[keyPath: plane].layers[index].file
            }
        }
        return copy
    }
}

/// One line of code, as a span in cells from the margin.
struct Line {
    var y: CGFloat
    var span: ClosedRange<CGFloat>
}

/// A code editor without a window, straight on the icon, with the fixed sparks. Together its parts fill the
/// cage: `inset` cells from the edge of the icon on every side. The active line ends with the caret.
/// `guide` adds the band, and the divider at that x.
func editor(id: String, name: String, note: String, inset: CGFloat, thickness: CGFloat, guide: CGFloat?, band: CGFloat = 0,
            number: ClosedRange<CGFloat>, margin: CGFloat, lines: [Line], active index: Int) -> Variant {
    let cage = Supercircle.mask.inset(inset * cell), current = lines[index]
    var ink = CGRect.null
    func code(_ line: Line) -> String {
        let x = (margin + line.span.lowerBound)...(margin + line.span.upperBound), half = thickness / 2 / cell
        ink = ink.union(area(x, (line.y - half)...(line.y + half)))
        return pill(x, y: line.y, height: thickness)
    }
    func digits(_ y: CGFloat) -> String {
        ink = ink.union(area(number, y...y))
        return pill(number, y: y, height: thickness * 0.8)
    }

    var guides: [Layer] = []
    if let guide {
        let strip = CGRect(x: cage.frame.minX, y: (current.y - band / 2) * cell, width: cage.frame.width, height: band * cell)
        let rule = CGRect(x: guide * cell - 4, y: cage.frame.minY, width: 8, height: cage.frame.height)
        ink = ink.union(strip).union(rule)
        guides = [Layer(file: "divider", tone: ruleTone, path: block(rule, radius: 4), glass: false),
                  Layer(file: "active-band", tone: bandTone, path: block(strip, radius: 24), glass: false)]
    }
    let quiet = lines.indices.filter { $0 != index }.map { lines[$0] }
    // The big spark stands where the last numbers would be.
    let numbers = quiet.filter { $0.y < 7 }.map { digits($0.y) }.joined(), text = quiet.map(code).joined()
    let line = digits(current.y) + code(current)
    let caret = CGRect(x: (margin + current.span.upperBound + 0.3) * cell - 13, y: (current.y - 0.45) * cell, width: 26, height: 0.9 * cell)

    precondition(abs(ink.midX - canvas / 2) < 0.01 && abs(ink.midY - canvas / 2) < 0.01, "\(id) is off center: \(ink)")
    precondition(abs(ink.minX - cage.frame.minX) < 0.01 && abs(ink.minY - cage.frame.minY) < 0.01, "\(id) does not fill its cage: \(ink)")
    return Variant(
        id: id, name: name, note: note, cage: cage,
        guides: Plane(translucency: 0.5, shadow: 0, specular: true, layers: guides),
        code  : Plane(translucency: 0, shadow: 0, specular: false, layers: [
            Layer(file: "numbers", tone: digitTone, path: numbers, glass: false),
            Layer(file: "code", tone: codeTone, path: text, glass: false),
        ]),
        // The caret has the color of the sparks: both are where the next code comes from.
        active: Plane(translucency: 0.1, shadow: 0.3, specular: true, layers: [
            Layer(file: "active-line", tone: lineTone, path: line),
            Layer(file: "caret", tone: sparkTone, path: block(caret, radius: 13)),
        ]),
        sparks: Plane(translucency: 0.2, shadow: 0.5, specular: true, layers: [
            Layer(file: "sparks", tone: sparkTone, path: spark(x: 2.75, y: 9.25, reachX: 138, reachY: 172, waist: 0.1, tip: 9)
                + spark(x: 1.1, y: 7.1, reachX: 46, reachY: 58, waist: 0.16, tip: 7)),
        ])
    )
}

let variants = [
    editor(id: "P", name: "Solo editor", note: "Divisore, fascia attiva e cursore",
           inset: 2.25, thickness: 34, guide: 3.85, band: 1.1, number: 2.55...3, margin: 4.7,
           lines: [Line(y: 2.75, span: 0...3), Line(y: 4.05, span: 1...4.6), Line(y: 5.35, span: 2...3.5),
                   Line(y: 6.65, span: 2...4), Line(y: 7.95, span: 1...3.4), Line(y: 9.25, span: 0...0.8)],
           active: 3),
    editor(id: "Q", name: "Essenziale", note: "Solo numeri, codice e cursore",
           inset: 2.5625, thickness: 32, guide: nil, number: 2.5625...3, margin: 4.7,
           lines: [Line(y: 2.75, span: 0...3), Line(y: 4.05, span: 1...4.7375), Line(y: 5.35, span: 2...3.5),
                   Line(y: 6.65, span: 2...4), Line(y: 7.95, span: 1...3.4), Line(y: 9.25, span: 0...0.8)],
           active: 3),
    editor(id: "R", name: "Editor presente", note: "Più grande, allineata ai pixel",
           inset: 2, thickness: cell / 2, guide: 4, band: 1.25, number: 2.5...3, margin: 5,
           lines: [Line(y: 2.25, span: 0...3), Line(y: 3.75, span: 1...4.5), Line(y: 5.25, span: 1...3.5),
                   Line(y: 6.75, span: 1...3), Line(y: 8.25, span: 1...4), Line(y: 9.75, span: 0...1)],
           active: 2),
].map(\.numbered)
let recommended = variants[2]

let backdropSVG = """
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <linearGradient id="silver" x1="0" y1="0" x2="0" y2="1">
    <stop stop-color="\(hex(backdrop.light[0]))"/>
    <stop offset="1" stop-color="\(hex(backdrop.light[1]))"/>
  </linearGradient>
  <path fill="url(#silver)" d="M0 0H1024V1024H0Z"/>
</svg>

"""

// MARK: - Files

let files = FileManager.default

func write(_ text: String, to url: URL) throws {
    try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: url, atomically: true, encoding: .utf8)
}

func document(_ v: Variant) -> URL {
    v.id == recommended.id
        ? folder.deletingLastPathComponent().deletingLastPathComponent().appending(path: "CoCo/AppIcon.icon")
        : folder.appending(path: "variants/CoCo-\(v.id).icon")
}

/// `forcedDark` makes the dark look the default one: an .icns only holds the default.
func writeDocument(_ v: Variant, to document: URL, forcedDark: Bool = false) throws {
    let json: [String: Any] = [
        "fill-specializations": [
            ["value": ["linear-gradient": (forcedDark ? backdrop.dark : backdrop.light).map(composer)]],
            ["appearance": "dark", "value": ["linear-gradient": backdrop.dark.map(composer)]],
        ],
        // Icon Composer lists groups from the front to the back.
        "groups": v.planes.reversed().map { $0.json(forcedDark: forcedDark) },
        "supported-platforms": ["squares": ["macOS"]],
    ]
    let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try write(String(decoding: data, as: UTF8.self) + "\n", to: document.appending(path: "icon.json"))
    for layer in v.layers {
        try write(layer.svg, to: document.appending(path: "Assets/\(layer.file).svg"))
    }
}

@discardableResult
func run(_ tool: String, _ arguments: [String]) throws -> String {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { fatalError("\(tool) failed:\n\(output)") }
    return output
}

// MARK: - Previews

func image(_ url: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fatalError("cannot read \(url.path)") }
    return image
}

/// The 16 and 32 px icons as Xcode's asset compiler draws them. Fails if it rejects the document.
func compiled(_ v: Variant, dark: Bool, pixels: Int) throws -> CGImage {
    let output = work.appending(path: "\(v.id)-\(dark ? "dark" : "light")")
    let icns = output.appending(path: "AppIcon.icns")
    if !files.fileExists(atPath: icns.path) {
        let source = output.appending(path: "AppIcon.icon")
        try writeDocument(v, to: source, forcedDark: dark)
        let report = try run("/usr/bin/xcrun", [
            "actool", source.path, "--compile", output.path, "--app-icon", "AppIcon", "--platform", "macosx",
            "--minimum-deployment-target", "26.0", "--output-partial-info-plist", output.appending(path: "info.plist").path,
            "--errors", "--warnings", "--notices",
        ])
        guard files.fileExists(atPath: icns.path), !report.contains("actool.warnings"), !report.contains("actool.document.warnings")
        else { fatalError("actool rejected \(v.id):\n\(report)") }
    }
    let source = CGImageSourceCreateWithURL(icns as CFURL, nil)!
    return (0..<CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
        .first { $0.width == pixels }!
}

/// The icon as Finder shows it: the glass body on 824/1024 of a transparent canvas.
func icon(_ v: Variant, _ rendition: String, pixels: Int) throws -> CGImage {
    if pixels <= 32 { return try compiled(v, dark: rendition == "Dark", pixels: pixels) }
    let side = CGFloat(pixels), inset = side * 100 / 1024
    return Sheet(side, side).draw(try body(v, rendition), CGRect(x: inset, y: inset, width: side - 2 * inset, height: side - 2 * inset)).image
}

/// The glass body alone, edge to edge on 1024 px.
func body(_ v: Variant, _ rendition: String) throws -> CGImage {
    let body = work.appending(path: "\(v.id)-\(rendition).png")
    if !files.fileExists(atPath: body.path) {
        var arguments = [document(v).path, "--export-image", "--output-file", body.path, "--platform", "macOS",
                         "--rendition", rendition, "--width", "1024", "--height", "1024", "--scale", "1"]
        if rendition.hasPrefix("Tinted") { arguments += ["--tint-color", "0.6", "--tint-strength", "0.35"] }
        try run(ictool, arguments)
    }
    return image(body)
}

/// A bitmap with its origin at the top left.
final class Sheet {
    let context: CGContext, width, height: CGFloat
    var image: CGImage { context.makeImage()! }

    init(_ width: CGFloat, _ height: CGFloat) {
        (self.width, self.height) = (width, height)
        context = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
    }

    @discardableResult
    func draw(_ image: CGImage, _ frame: CGRect, sharp: Bool = false) -> Sheet {
        context.interpolationQuality = sharp ? .none : .high
        context.draw(image, in: CGRect(x: frame.minX, y: height - frame.maxY, width: frame.width, height: frame.height))
        return self
    }

    func fill(_ frame: CGRect, _ colors: [Int], diagonal: Bool = false) {
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: (colors + [colors.last!]).map(color) as CFArray, locations: nil)!
        let area = CGRect(x: frame.minX, y: height - frame.maxY, width: frame.width, height: frame.height)
        context.saveGState()
        context.clip(to: area)
        context.drawLinearGradient(gradient, start: CGPoint(x: area.minX, y: area.maxY),
                                   end: CGPoint(x: diagonal ? area.maxX : area.minX, y: area.minY), options: [])
        context.restoreGState()
    }

    func text(_ string: String, x: CGFloat, y: CGFloat, size: CGFloat, _ hex: Int, weight: NSFont.Weight = .regular, leading: Bool = false) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(cgColor: color(hex))!,
        ]))
        context.textPosition = CGPoint(x: leading ? x : x - CTLineGetTypographicBounds(line, nil, nil, nil) / 2, y: height - y)
        CTLineDraw(line, context)
    }

    func save(_ name: String) throws {
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: preview.appending(path: name))
    }
}

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let graphite  = [0x111113, 0x050506]
let solarized = [0xFDF6E3, 0xEEE8D5]
let wallpaper = [0x2E4A62, 0x8C6F86, 0xD9A27C]

func variantsSheet() throws {
    let sheet = Sheet(1920, 1760), column = sheet.width / 3
    for (row, look) in [("Dark", graphite, 0xDCE4F5, 0x8A8F9B), ("Default", solarized, 0x073642, 0x586E75)].enumerated() {
        let top = CGFloat(row) * 880
        sheet.fill(CGRect(x: 0, y: top, width: sheet.width, height: 880), look.1)
        for (index, v) in variants.enumerated() {
            let middle = column * (CGFloat(index) + 0.5)
            sheet.draw(try icon(v, look.0, pixels: 512), CGRect(x: middle - 256, y: top + 48, width: 512, height: 512))
            sheet.text("\(v.id)  \(v.name)", x: middle, y: top + 612, size: 28, look.2, weight: .semibold)
            sheet.text(v.note, x: middle, y: top + 650, size: 21, look.3)
            // Actual pixels, then the 32 and 16 px ones enlarged without smoothing.
            var x = middle - 256
            for (size, shown) in [(64, 64), (32, 32), (16, 16), (32, 128), (16, 128)] {
                let side = CGFloat(shown)
                sheet.draw(try icon(v, look.0, pixels: size), CGRect(x: x, y: top + 762 - side / 2, width: side, height: side), sharp: true)
                x += side + 36
            }
        }
    }
    try sheet.save("variants-sheet.png")
}

func sizesSheet() throws {
    let sheet = Sheet(1920, 1780)
    let sizes = [512, 128, 64, 32, 16]
    for (row, look) in [("Dark", graphite, 0x8A8F9B), ("Default", solarized, 0x586E75)].enumerated() {
        let top = CGFloat(row) * 620
        sheet.fill(CGRect(x: 0, y: top, width: sheet.width, height: 620), look.1)
        // Actual pixels on the left, then 32 and 16 px enlarged without smoothing.
        var x: CGFloat = 40
        for size in sizes {
            let side = CGFloat(size)
            sheet.draw(try icon(recommended, look.0, pixels: size), CGRect(x: x, y: top + 290 - side / 2, width: side, height: side))
            sheet.text("\(size)", x: x + side / 2, y: top + 580, size: 20, look.2)
            x += side + 44
        }
        for (index, size) in [32, 16].enumerated() {
            let left = 1090 + CGFloat(index) * 410
            sheet.draw(try icon(recommended, look.0, pixels: size), CGRect(x: left, y: top + 98, width: 384, height: 384), sharp: true)
            sheet.text("\(size) px, ingrandita \(384 / size)x", x: left + 192, y: top + 580, size: 20, look.2)
        }
    }
    let looks = ["Dark", "Default", "ClearDark", "ClearLight", "TintedDark", "TintedLight"]
    sheet.fill(CGRect(x: 0, y: 1240, width: sheet.width, height: 540), wallpaper, diagonal: true)
    for (index, look) in looks.enumerated() {
        let middle = 320 * (CGFloat(index) + 0.5)
        sheet.draw(try icon(recommended, look, pixels: 300), CGRect(x: middle - 150, y: 1320, width: 300, height: 300))
        sheet.text(look == "Default" ? "Light" : look, x: middle, y: 1680, size: 22, 0xFFFFFF, weight: .medium)
    }
    try sheet.save("recommended-sizes.png")
}

/// The real background, at 2x, with the icon where layout.env puts it. Top: Dark Mode. Bottom: Light Mode.
func dmgComposite() throws {
    let tiff = folder.appending(path: "../dmg/background.tiff").standardizedFileURL
    guard let source = CGImageSourceCreateWithURL(tiff as CFURL, nil),
          let window = (0..<CGImageSourceGetCount(source)).compactMap({ CGImageSourceCreateImageAtIndex(source, $0, nil) })
              .first(where: { $0.width == 1320 }) else { fatalError("no 2x image in \(tiff.path)") }
    let applications = NSWorkspace.shared.icon(forFile: "/Applications")
    var proposed = CGRect(x: 0, y: 0, width: 256, height: 256)
    let folderIcon = applications.cgImage(forProposedRect: &proposed, context: nil, hints: nil)!
    let sheet = Sheet(1320, 1600)
    for (row, look) in ["Dark", "Default"].enumerated() {
        let top = CGFloat(row) * 800
        sheet.draw(window, CGRect(x: 0, y: top, width: 1320, height: 800))
        sheet.draw(try icon(recommended, look, pixels: 256), CGRect(x: 360 - 128, y: top + 296 - 128, width: 256, height: 256))
        sheet.draw(folderIcon, CGRect(x: 960 - 128, y: top + 296 - 128, width: 256, height: 256))
        // Finder draws names in black over a picture, whatever the appearance.
        sheet.text("CoCo", x: 360, y: top + 296 + 128 + 36, size: 26, 0x000000)
        sheet.text("Applications", x: 960, y: top + 296 + 128 + 36, size: 26, 0x000000)
    }
    try sheet.save("dmg-composite.png")
}

/// Points along a path, close enough to measure with.
func samples(_ path: CGPath) -> [CGPoint] {
    var points: [CGPoint] = [], last = CGPoint.zero
    path.applyWithBlock { element in
        let e = element.pointee, start = last
        func add(_ position: (CGFloat) -> CGPoint) { points += (1...400).map { position(CGFloat($0) / 400) } }
        switch e.type {
        case .moveToPoint: last = e.points[0]
        case .addLineToPoint:
            let end = e.points[0]
            add { CGPoint(x: start.x + (end.x - start.x) * $0, y: start.y + (end.y - start.y) * $0) }
            last = end
        case .addCurveToPoint:
            let (a, b, end) = (e.points[0], e.points[1], e.points[2])
            add { t in
                let u = 1 - t, w = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
                return CGPoint(x: w.0 * start.x + w.1 * a.x + w.2 * b.x + w.3 * end.x,
                               y: w.0 * start.y + w.1 * a.y + w.2 * b.y + w.3 * end.y)
            }
            last = end
        default: break
        }
    }
    return points
}

/// The smallest and the largest distance from the inner curve to the outer one.
func gap(_ inner: Supercircle, _ outer: Supercircle) -> ClosedRange<CGFloat> {
    let outside = samples(outer.path)
    let distances = samples(inner.path).map { point in outside.map { hypot($0.x - point.x, $0.y - point.y) }.min()! }
    return distances.min()!...distances.max()!
}

/// The recommended icon under its own geometry.
func constructionSheet() throws {
    let v = recommended, mask = Supercircle.mask, cage = v.cage
    let p = cage.frame.minX, measured = gap(cage, mask)
    precondition(measured.lowerBound > p * 0.97 && measured.upperBound < p * 1.03, "the corners are not concentric")

    let sheet = Sheet(1820, 1184), origin = CGPoint(x: 80, y: 80), context = sheet.context
    let accent = 0xFFB454, ink = 0xDCE4F5, dim = 0x8A8F9B
    func it(_ value: CGFloat) -> String { n((value * 100).rounded() / 100).replacingOccurrences(of: ".", with: ",") }
    sheet.fill(CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height), graphite)
    context.setAlpha(0.6)
    sheet.draw(try body(v, "Dark"), CGRect(origin: origin, size: mask.frame.size))
    context.setAlpha(1)

    // Canvas units, y down, from here to restore.
    context.saveGState()
    context.translateBy(x: origin.x, y: sheet.height - origin.y)
    context.scaleBy(x: 1, y: -1)
    func stroke(_ path: CGPath, _ hex: Int, _ alpha: CGFloat, width: CGFloat, dash: [CGFloat] = []) {
        context.setStrokeColor(color(hex).copy(alpha: alpha)!)
        context.setLineWidth(width)
        context.setLineDash(phase: 0, lengths: dash)
        context.addPath(path)
        context.strokePath()
    }
    func line(_ a: CGPoint, _ b: CGPoint) -> CGPath {
        let path = CGMutablePath()
        path.move(to: a)
        path.addLine(to: b)
        return path
    }
    func circle(_ center: CGPoint, _ radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), transform: nil)
    }
    for index in 0...12 {
        let at = CGFloat(index) * cell
        stroke(line(CGPoint(x: at, y: 0), CGPoint(x: at, y: canvas)), ink, 0.09, width: 1)
        stroke(line(CGPoint(x: 0, y: at), CGPoint(x: canvas, y: at)), ink, 0.09, width: 1)
    }
    stroke(line(CGPoint(x: 0, y: canvas), CGPoint(x: canvas, y: 0)), ink, 0.35, width: 1, dash: [10, 6])
    stroke(line(.zero, CGPoint(x: canvas, y: canvas)), ink, 0.35, width: 1, dash: [10, 6])
    stroke(mask.path, accent, 1, width: 3)
    stroke(cage.path, accent, 1, width: 3, dash: [14, 9])

    // One center for both corner circles: that is what concentric means.
    let center = CGPoint(x: canvas - maskRadius, y: maskRadius)
    stroke(circle(center, maskRadius), ink, 0.75, width: 1.5, dash: [8, 6])
    stroke(circle(center, cage.radius), ink, 0.75, width: 1.5, dash: [8, 6])
    stroke(line(center, CGPoint(x: center.x, y: 0)), ink, 1, width: 2)
    stroke(line(center, CGPoint(x: center.x + cage.radius, y: center.y)), ink, 1, width: 2)
    context.setFillColor(color(ink))
    context.addPath(circle(center, 6))
    context.fillPath()

    // The margin, on all four sides.
    let middle = canvas / 2, far = canvas - p
    for (a, b) in [(CGPoint(x: 0, y: middle), CGPoint(x: p, y: middle)), (CGPoint(x: far, y: middle), CGPoint(x: canvas, y: middle)),
                   (CGPoint(x: middle, y: 0), CGPoint(x: middle, y: p)), (CGPoint(x: middle, y: far), CGPoint(x: middle, y: canvas))] {
        stroke(line(a, b), accent, 1, width: 2)
        for end in [a, b] {
            let tick = a.y == b.y ? CGVector(dx: 0, dy: 10) : CGVector(dx: 10, dy: 0)
            stroke(line(CGPoint(x: end.x - tick.dx, y: end.y - tick.dy), CGPoint(x: end.x + tick.dx, y: end.y + tick.dy)), accent, 1, width: 2)
        }
    }
    context.restoreGState()

    func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ hex: Int) {
        sheet.text(text, x: origin.x + x, y: origin.y + y, size: 26, hex, weight: .semibold)
    }
    label("p", p / 2, middle - 16, accent)
    label("p", canvas - p / 2, middle - 16, accent)
    label("p", middle + 24, p / 2 + 9, accent)
    label("p", middle + 24, canvas - p / 2 + 9, accent)
    label("R", center.x - 20, 76, ink)
    label("r", center.x + 26, center.y + 30, ink)

    let left: CGFloat = 1180
    sheet.text("\(v.id)  \(v.name)", x: left, y: 128, size: 38, ink, weight: .semibold, leading: true)
    let rows: [(String, String)] = [
        ("Squircle dell'icona", "1024 × 1024, R = \(it(maskRadius))"),
        ("Margine, uguale sui 4 lati", "p = \(it(p)) (\(it(p / cell)) celle su 12)"),
        ("Gabbia, non disegnata", "\(it(cage.frame.width)) × \(it(cage.frame.height))"),
        ("Rapporto", "1:1, centro in (512, 512)"),
        ("Raggio concentrico", "r = R − p = \(it(maskRadius)) − \(it(p)) = \(it(cage.radius))"),
        ("Distanza misurata fra le curve", "da \(it(measured.lowerBound)) a \(it(measured.upperBound))"),
        ("Cosa tocca la gabbia", v.guides.layers.isEmpty ? "Numeri a sinistra, righe sugli altri lati" : "Divisore in alto e in basso, fascia ai lati"),
    ]
    for (index, row) in rows.enumerated() {
        let y = 214 + CGFloat(index) * 96
        sheet.text(row.0, x: left, y: y, size: 21, dim, leading: true)
        sheet.text(row.1, x: left, y: y + 36, size: 27, ink, weight: .medium, leading: true)
    }
    sheet.text("Continua: maschera dell'icona. Tratteggiata: gabbia dell'editor.", x: left, y: 1040, size: 19, dim, leading: true)
    sheet.text("Curva continua di Apple (.continuous), la stessa di CoCoRadii.", x: left, y: 1070, size: 19, dim, leading: true)
    try sheet.save("construction-grid.png")
}

// MARK: - Output

try files.createDirectory(at: preview, withIntermediateDirectories: true)
try files.createDirectory(at: work, withIntermediateDirectories: true)
for v in variants { try writeDocument(v, to: document(v)) }
try write(backdropSVG, to: folder.appending(path: "layers/00-backdrop.svg"))
for layer in recommended.layers { try write(layer.svg, to: folder.appending(path: "layers/\(layer.file).svg")) }

try variantsSheet()
try sizesSheet()
try dmgComposite()
try constructionSheet()

try files.removeItem(at: work)
print("Icon and previews written: \(preview.path)")
