#if os(macOS)
import SwiftUI

/// One of several parts, which gives way to the next as `SectionWords`' light goes from the one to the other.
struct SectionPager<Section: Hashable, Page: View>: View {

    let sections: [Section]
    let chosen  : Section

    @ViewBuilder
    let page: (Section) -> Page

    @State
    private var course = SectionTransition.Course()

    /// Behind `chosen` for as long as it takes to know which way to go.
    @State
    private var shown: Section?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let shown = shown ?? chosen

        ZStack(alignment: .top) {
            page(shown)
                .id(shown)
                .transition(SectionTransition(course: course, reducesMotion: reducesMotion))
        }
        .clipped()
        // Known from the start, or the first change would be over before its motion begins.
        .onAppear { self.shown = chosen }
        .onChange(of: chosen) { old, new in
            course.isForward = (sections.firstIndex(of: new) ?? 0) >= (sections.firstIndex(of: old) ?? 0)
            withAnimation(reducesMotion ? SectionTransition.reduced : SectionTransition.animation) { self.shown = new }
        }
    }
}
#endif
