#if os(macOS)
import SwiftUI

/// The open files in a row over the text, which scrolls once they are too many, and what there is to know of the one that
/// is shown.
struct EditorTabBar: View {

    static let height: CGFloat = EditorTabItem.height + 8

    /// Before the first tab and after the last, and over which those that go on out of sight fade.
    private static let edge: CGFloat = 12

    let session : EditorSession
    let onReveal: (URL) -> Void

    @Namespace
    private var capsule

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 0) {
            tabs
            if let document = session.active, document.phase == .open {
                EditorDocumentStatus(document: document)
                    .padding(.trailing, 16)
            }
        }
    }

    private var tabs: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(session.tabs) { document in
                        let path = document.file?.relativePath ?? document.name
                        EditorTabItem(
                            name    : document.name,
                            path    : path,
                            mark    : EditorTabItem.Mark(document),
                            light   : document.glow.latest,
                            isChosen: document.id == session.activeID,
                            capsule : capsule,
                            onChoose: { session.choose(document.id) },
                            onClose : { Task { await session.close(document.id) } },
                            onReveal: { onReveal(document.file?.url ?? document.url) },
                            onCopy  : { Self.copy(path) }
                        )
                        .id(document.id)
                        .transition(.opacity)
                    }
                }
                .frame(height: Self.height)
                .animation(reducesMotion ? nil : .smooth(duration: 0.22), value: session.tabs.map(\.id))
                .animation(reducesMotion ? nil : .smooth(duration: 0.22), value: session.activeID)
            }
            .contentMargins(.horizontal, Self.edge, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: Self.edge)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: Self.edge)
                }
            }
            .onChange(of: session.activeID, initial: true) { old, new in
                guard let new else { return }

                withAnimation(old == new || reducesMotion ? nil : .smooth(duration: 0.22)) { scroll.scrollTo(new) }
            }
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Open files")
    }

    static func copy(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }
}
#endif
