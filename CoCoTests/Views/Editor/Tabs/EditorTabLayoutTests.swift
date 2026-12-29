#if os(macOS)
import CoreGraphics
import Testing
@testable import CoCo

@Suite("Editor tab widths")
struct EditorTabLayoutTests {

    /// Just enough for 7 tabs and what is between them.
    private static let seven = 7 * EditorTabLayout.minimumTabWidth + 6 * EditorTabLayout.spacing

    @Test("The tabs fill the bar as long as each can be read", arguments: 1...7)
    func fills(count: Int) {
        let layout = EditorTabLayout(count: count, width: Self.seven)
        let total  = CGFloat(count) * layout.tabWidth + CGFloat(count - 1) * EditorTabLayout.spacing
        #expect(abs(total - Self.seven) < 0.001 && !layout.isScrolling)
        #expect(layout.tabWidth >= EditorTabLayout.minimumTabWidth)
    }

    @Test("One more than fit, they keep the least width and scroll, also in a bar with no room at all")
    func overflows() {
        for (count, width) in [(8, Self.seven), (7, Self.seven - 1), (40, Self.seven), (1, 60), (1, 0), (3, -6)] {
            let layout = EditorTabLayout(count: count, width: width)
            #expect(layout.tabWidth == EditorTabLayout.minimumTabWidth && layout.isScrolling)
        }
    }
}
#endif
