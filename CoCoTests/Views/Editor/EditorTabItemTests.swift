#if os(macOS)
import AppKit
import QuartzCore
import SwiftUI
import Testing
@testable import CoCo

/// The tab of a file: what is at its end, what the × does under the pointer, and what the pin does when pressed.
@MainActor
@Suite("Editor tabs", .serialized, .timeLimit(.minutes(1)))
final class EditorTabItemTests: EditorBench {

    /// One needs a namespace, which only a view has.
    private struct Tab: View {

        let mark          : EditorTabItem.Mark?
        let isChosen      : Bool
        var isCloseHovered = false
        var name           = "Notes.swift"
        var width: CGFloat = 160
        var isPinned       = false
        var scheme         = ColorScheme.light

        @Namespace
        private var capsule

        var body: some View {
            EditorTabItem(
                name          : name,
                path          : "Sources/\(name)",
                mark          : mark,
                isChosen      : isChosen,
                isPinned      : isPinned,
                capsule       : capsule,
                onChoose      : {},
                onClose       : {},
                onReveal      : {},
                onCopy        : {},
                isCloseHovered: isCloseHovered
            )
            .frame(width: width)
            .environment(\.colorScheme, scheme)
        }
    }

    private func show(_ tab: Tab) -> NSView {
        let view = NSHostingView(rootView: tab)
        view.frame.size    = view.fittingSize
        window.contentView = NSView(frame: CGRect(x: 0, y: 0, width: 420, height: 300))
        window.contentView?.addSubview(view)
        window.layoutIfNeeded()
        return view
    }

    /// What is drawn at the end of a tab, 16 points wide and 7 from its edge, by how far it is from the middle. The pin is
    /// just before that, as wide.
    private func end(of tab: Tab, from edge: CGFloat = 15) throws -> (middle: [NSColor], ring: [NSColor]) {
        let view  = show(tab)
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale  = CGFloat(image.pixelsWide) / view.bounds.width
        let center = CGPoint(x: view.bounds.width - edge, y: EditorTabItem.height / 2)
        func colors(_ reach: CGFloat) -> [NSColor] {
            stride(from: -reach, through: reach, by: 0.5).flatMap { step in
                [CGPoint(x: center.x + step, y: center.y), CGPoint(x: center.x, y: center.y + step)]
            }
            .compactMap { image.colorAt(x: Int($0.x * scale), y: Int($0.y * scale)) }
        }
        return (colors(3), Array(colors(6).prefix(4)))
    }

    @Test("The × is on the chosen tab, or what there is to say of its file, and on no other until the pointer is there")
    func close() throws {
        func isEmpty(_ colors: [NSColor]) -> Bool { Set(colors).count == 1 }
        #expect(try !isEmpty(end(of: Tab(mark: nil, isChosen: true)).middle))
        #expect(try isEmpty(end(of: Tab(mark: nil, isChosen: false)).middle))
        let cross = try end(of: Tab(mark: nil, isChosen: true)).middle
        for mark in [EditorTabItem.Mark.edited, .divided, .stopped, .locked] {
            for isChosen in [true, false] {
                let sign = try end(of: Tab(mark: mark, isChosen: isChosen)).middle
                #expect(!isEmpty(sign) && sign != cross)
            }
        }
    }

    @Test("Under the pointer the × is brighter and has a round light behind it, and the tab stays as wide")
    func glows() throws {
        let rest = try end(of: Tab(mark: nil, isChosen: true))
        let lit  = try end(of: Tab(mark: nil, isChosen: true, isCloseHovered: true))
        #expect(rest.middle != lit.middle && rest.ring != lit.ring)

        let widths = [nil, EditorTabItem.Mark.edited, .divided, .stopped, .locked].flatMap { mark in
            [true, false].flatMap { isChosen in
                [true, false].map { show(Tab(mark: mark, isChosen: isChosen, isCloseHovered: $0)).fittingSize }
            }
        }
        #expect(Set(widths.map(\.width)).count == 1 && Set(widths.map(\.height)) == [EditorTabItem.height])
    }

    @Test("A long name that gives way to a short one is never seen past the pin, and none is cut at rest", arguments: [
        EditorTabLayout.minimumTabWidth, 240, 480,
    ], [false, true])
    func longToShort(width: CGFloat, isPinned: Bool) throws {
        let long = String(repeating: "VeryLongComponentName", count: 5) + ".swift"
        let host = NSHostingView(rootView: Tab(mark: nil, isChosen: true, name: long, width: width, isPinned: isPinned))
        host.frame.size    = host.fittingSize
        window.contentView = NSView()
        // Wide enough to cut nothing itself.
        window.setContentSize(CGSize(width: 600, height: 300))
        window.contentView?.addSubview(host)
        window.layoutIfNeeded()
        let label = try #require(views(MetalBlurText.RenderView.self, under: host).first)
        let metal = try #require(label.layer?.sublayers?.compactMap { $0 as? CAMetalLayer }.first)
        // The × and the pin before it are 16 points wide each, 7 from the end, pinned or not. Half a point is for what is
        // rounded to pixels.
        let close = width - 39 + 0.5
        func place() -> CGRect { host.convert(label.bounds, from: label).insetBy(dx: 0.1, dy: 0.1) }
        func sight() -> CGRect { host.convert(label.visibleRect, from: label) }
        #expect(place().maxX <= close && sight().contains(place()))

        host.rootView = Tab(mark: nil, isChosen: true, name: "a.swift", width: width, isPinned: isPinned)
        window.layoutIfNeeded()
        #expect(views(MetalBlurText.RenderView.self, under: host).first === label)
        #expect(host.frame.width == width && sight().minX >= 0 && sight().maxX <= close && sight().contains(place()))
        // With Reduce Motion there is no name on its way out. Otherwise it is wider than the room, and only cut.
        let drawn = place().minX + metal.frame.maxX
        #expect(MotionPreferences.reducesMotion ? drawn < close : drawn > close)
    }

    @Test("A name that is too long for the tab comes already cut to it, and none of it is drawn past that", arguments: [
        EditorTabLayout.minimumTabWidth, 240, 480,
    ], [false, true])
    func shortToLong(width: CGFloat, isPinned: Bool) throws {
        let long = String(repeating: "VeryLongComponentName", count: 5) + ".swift"
        let host = NSHostingView(rootView: Tab(mark: nil, isChosen: true, name: "a.swift", width: width, isPinned: isPinned))
        host.frame.size    = host.fittingSize
        window.contentView = NSView()
        window.setContentSize(CGSize(width: 600, height: 300))
        window.contentView?.addSubview(host)
        window.layoutIfNeeded()
        let label = try #require(views(MetalBlurText.RenderView.self, under: host).first)
        let metal = try #require(label.layer?.sublayers?.compactMap { $0 as? CAMetalLayer }.first)

        // The first frame of the change is drawn by now, and no later one.
        host.rootView = Tab(mark: nil, isChosen: true, name: long, width: width, isPinned: isPinned)
        window.layoutIfNeeded()
        #expect(views(MetalBlurText.RenderView.self, under: host).first === label)
        // There are 6 points around the letters.
        let drawn = metal.frame.width - 12
        #expect(drawn > 0 && drawn <= label.bounds.width + 0.5)
        let close = width - 39 + 0.5
        #expect(host.convert(label.bounds, from: label).maxX <= close)
    }

    @Test("The pin is filled on a pinned tab, hollow on the chosen one, on no other at rest, and VoiceOver tells of it", arguments: [
        ColorScheme.light, .dark,
    ])
    func pin(scheme: ColorScheme) throws {
        for mark in [nil, EditorTabItem.Mark.edited] {
            for isChosen in [true, false] {
                let loose  = Tab(mark: mark, isChosen: isChosen, scheme: scheme)
                let pinned = Tab(mark: mark, isChosen: isChosen, isPinned: true, scheme: scheme)
                #expect(try end(of: pinned, from: 31).middle != end(of: loose, from: 31).middle)
                #expect(try (Set(end(of: loose, from: 31).middle).count == 1) == !isChosen)
                #expect(try end(of: pinned).middle == end(of: loose).middle)
                #expect(show(pinned).fittingSize == show(loose).fittingSize)
            }
        }
        let tab = try #require(controls(.button) { show(Tab(mark: .edited, isChosen: true, isPinned: true)) }.first)
        let value = (tab as? NSObject)?.perform(NSSelectorFromString("accessibilityValue"))?.takeUnretainedValue()
        #expect(value as? String == "Pinned, Not saved yet")
    }

    @Test("Pressing the pin pins the file and pressing it again lets it go, and the tab that is shown stays")
    func pinPress() async throws {
        let project = try ProjectFolder(["a.txt": "a\n", "b.txt": "b\n"])
        let session = EditorSession(folder: project.root, files: EditorFileStore())
        session.open(project.url("a.txt"))
        let document = try #require(session.active)
        document.isPinned = true
        session.open(project.url("b.txt"))
        document.isPinned = false
        let chosen = session.activeID
        try #require(session.tabs.count == 2 && chosen != document.id)
        let view = NSHostingView(rootView: EditorTabBar(session: session, onReveal: { _ in }).frame(width: 500))
        window.setContentSize(CGSize(width: 500, height: 60))
        window.contentView = view

        /// The pin of the first tab.
        func press(_ label: String) throws {
            window.layoutIfNeeded()
            let pin = try #require(controls(.button) { view }.first { ($0.accessibilityLabel?() ?? "").lowercased().hasSuffix("pin tab") })
            #expect(pin.accessibilityLabel?() == label)
            #expect(pin.accessibilityPerformPress?() == true)
        }
        try press("Pin Tab")
        try await wait { document.isPinned }
        try press("Unpin Tab")
        try await wait { !document.isPinned }
        #expect(session.tabs.count == 2 && session.activeID == chosen)
    }

    @Test("VoiceOver finds the file, what pins it and what closes it, whether they can be seen or not")
    func labels() {
        for tab in [Tab(mark: nil, isChosen: true), Tab(mark: .edited, isChosen: true), Tab(mark: nil, isChosen: false)] {
            let buttons = controls(.button) { show(tab) }
            #expect(buttons.map { $0.accessibilityLabel?() } == ["Notes.swift", "Pin Tab", "Close Notes.swift"])
        }
    }

    @Test("The names are read on the band, on a tab under the pointer and on the chosen one, in every theme", arguments: CoCoTheme.allCases, [ColorScheme.light, .dark])
    func contrast(theme: CoCoTheme, scheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        func resolved(_ color: Color) -> Color.Resolved { color.resolve(in: environment) }
        let ground = resolved(Color(theme.groundColorName))
        let band   = resolved(.primary).over(ground, opacity: SettingsInk.track)
        for fill in [0, EditorTabItem.quietFill, EditorTabItem.hoverFill] {
            let tab = resolved(.primary).over(band, opacity: fill)
            #expect(resolved(SidebarInk.quiet).over(tab).contrast(with: tab) >= 4.5)
        }
        // The glass itself is the system's. This is what it is with Reduce Transparency.
        let thumb = resolved(SettingsInk.thumb(in: scheme)).over(resolved(Color(theme.surfaceColorName)))
        #expect(resolved(.primary).over(thumb).contrast(with: thumb) >= 4.5)
        // Of the ×, a sign and no word, at rest and lit.
        #expect(resolved(SidebarInk.quiet).over(thumb).contrast(with: thumb) >= 3)
        let light = resolved(.primary).over(thumb, opacity: 0.14)
        #expect(resolved(.primary).over(light).contrast(with: light) >= 4.5)
    }
}
#endif
