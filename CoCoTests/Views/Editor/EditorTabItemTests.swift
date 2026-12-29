#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The tab of a file: what is at its end, and what the × does under the pointer.
@MainActor
@Suite("Editor tabs", .serialized, .timeLimit(.minutes(1)))
final class EditorTabItemTests: EditorBench {

    /// One needs a namespace, which only a view has.
    private struct Tab: View {

        let mark          : EditorTabItem.Mark?
        let isChosen      : Bool
        var isCloseHovered = false

        @Namespace
        private var capsule

        var body: some View {
            EditorTabItem(
                name          : "Notes.swift",
                path          : "Sources/Notes.swift",
                mark          : mark,
                isChosen      : isChosen,
                capsule       : capsule,
                onChoose      : {},
                onClose       : {},
                onReveal      : {},
                onCopy        : {},
                isCloseHovered: isCloseHovered
            )
            .frame(width: 160)
            .environment(\.colorScheme, .light)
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

    /// What is drawn at the end of a tab, 16 points wide and 7 from its edge, by how far it is from the middle.
    private func end(of tab: Tab) throws -> (middle: [NSColor], ring: [NSColor]) {
        let view  = show(tab)
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale  = CGFloat(image.pixelsWide) / view.bounds.width
        let center = CGPoint(x: view.bounds.width - 15, y: EditorTabItem.height / 2)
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

    @Test("VoiceOver finds the file and what closes it, whether the × can be seen or not")
    func labels() {
        for tab in [Tab(mark: nil, isChosen: true), Tab(mark: .edited, isChosen: true), Tab(mark: nil, isChosen: false)] {
            let buttons = controls(.button) { show(tab) }
            #expect(buttons.map { $0.accessibilityLabel?() } == ["Notes.swift", "Close Notes.swift"])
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
