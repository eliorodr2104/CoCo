#if os(macOS)
import SwiftUI

/// The open files in a row over the text, which they fill evenly and scroll in once they are too many, and what there is to
/// do in the one that is shown. They lie in a band of their own, which keeps them apart from the text.
///
/// A file by itself has no tab, and the text its room. Only what there is to do in it is still there, when there is.
struct EditorTabBar: View {

    /// Around the tabs, in the band.
    private static let padding: CGFloat = 3
    /// Over which those that go on out of sight fade.
    private static let edge   : CGFloat = 16

    static let height: CGFloat = EditorTabItem.height + 2 * padding

    let session : EditorSession
    let onReveal: (URL) -> Void

    /// Whether there are more, before those in sight and after them.
    @State
    private var hidden = Hidden()

    @Namespace
    private var capsule

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var status: EditorDocumentStatus? {
        guard let document = session.active, document.phase == .open else { return nil }

        return EditorDocumentStatus(document: document)
    }

    var body: some View {
        if session.tabs.count > 1 {
            band {
                tabs
                status
            }
        } else if let status {
            // It stays without a height where it is empty, to tell VoiceOver once it is not.
            band {
                status
                    .padding(.leading, status.isEmpty ? 0 : 4)
                    .frame(height: status.isEmpty ? 0 : Self.height)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .frame(height: status.isEmpty ? 0 : nil)
            .opacity(status.isEmpty ? 0 : 1)
        }
    }

    private func band(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 0, content: content)
            .background(Color.primary.opacity(SettingsInk.track), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5) }
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
    }

    private var tabs: some View {
        GeometryReader { bar in
            strip(EditorTabLayout(count: session.tabs.count, width: bar.size.width - 2 * Self.padding))
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Open files")
    }

    private func strip(_ layout: EditorTabLayout) -> some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: EditorTabLayout.spacing) {
                    ForEach(session.tabs, id: \.slot) { document in
                        let path = document.file?.relativePath ?? document.name
                        EditorTabItem(
                            name       : document.name,
                            path       : path,
                            mark       : EditorTabItem.Mark(document),
                            light      : document.glow.latest,
                            isChosen   : document.id == session.activeID,
                            isTransient: document.id == session.transientID,
                            capsule    : capsule,
                            onChoose   : { session.choose(document.id) },
                            onClose    : { Task { await session.close(document.id) } },
                            onReveal   : { onReveal(document.file?.url ?? document.url) },
                            onCopy     : { Self.copy(path) },
                            onKeep     : { session.keep(document.id) }
                        )
                        .frame(width: layout.tabWidth)
                        .id(document.slot)
                        .transition(.opacity)
                    }
                }
                .frame(height: Self.height)
                .animation(reducesMotion ? nil : .smooth(duration: 0.22), value: session.tabs.map(\.slot))
                .animation(reducesMotion ? nil : .spring(duration: 0.28, bounce: 0.12), value: session.activeID)
            }
            .contentMargins(.horizontal, Self.padding, for: .scrollContent)
            .scrollDisabled(!layout.isScrolling)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onScrollGeometryChange(for: Hidden.self) { scroll in
                Hidden(before: scroll.visibleRect.minX > 1, after: scroll.visibleRect.maxX < scroll.contentSize.width - 1)
            } action: { hidden = $1 }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [hidden.before ? .clear : .black, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Self.edge)
                    Color.black
                    LinearGradient(colors: [.black, hidden.after ? .clear : .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Self.edge)
                }
            }
            .onChange(of: session.activeID, initial: true) { old, new in
                guard new != nil, let slot = session.active?.slot else { return }

                withAnimation(old == new || reducesMotion ? nil : .smooth(duration: 0.22)) { scroll.scrollTo(slot) }
            }
        }
    }

    private nonisolated struct Hidden: Equatable {

        var before = false
        var after  = false
    }

    static func copy(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }
}
#endif
