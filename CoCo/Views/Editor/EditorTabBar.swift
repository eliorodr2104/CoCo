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
    /// Between the band and the text.
    private static let gap    : CGFloat = 6

    static let height: CGFloat = EditorTabItem.height + 2 * padding

    /// What is in the band.
    private enum Shape {
        case nothing
        case status
        case tabs
    }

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

    private var shape: Shape {
        if session.tabs.count > 1 { return .tabs }

        return status.map(\.isEmpty) == false ? .status : .nothing
    }

    var body: some View {
        let shape  = shape
        let height = Self.height + Self.gap

        ZStack {
            if session.tabs.count > 1 {
                band {
                    tabs
                    status
                }
                .transition(.opacity)
            } else if let status {
                // It stays, unseen, where it is empty, to tell VoiceOver once it is not.
                band {
                    status
                        .padding(.leading, status.isEmpty ? 0 : 4)
                        .frame(height: Self.height)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .opacity(status.isEmpty ? 0 : 1)
                .transition(.opacity)
            }
        }
        // The band keeps its height and hangs from the text: it comes out from above with the room it is given, and goes
        // back there.
        .frame(height: height)
        .modifier(Room(height: shape == .nothing ? 0 : height))
        .animation(reducesMotion ? nil : .smooth(duration: 0.24), value: shape)
    }

    private func band(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 0, content: content)
            .background(Color.primary.opacity(SettingsInk.track), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5) }
            .padding(.horizontal, 8)
            .padding(.bottom, Self.gap)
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
                            isPinned   : document.isPinned,
                            capsule    : capsule,
                            onChoose   : { session.choose(document.id) },
                            onClose    : { Task { await session.close(document.id) } },
                            onReveal   : { onReveal(document.file?.url ?? document.url) },
                            onCopy     : { Self.copy(path) },
                            onPin      : { document.isPinned.toggle() }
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

    /// The height the band has on its way in and out. A plain frame would only move what is in it, and the text under it
    /// would be in its new place at once.
    private struct Room: ViewModifier, Animatable {

        var height: CGFloat

        nonisolated var animatableData: CGFloat {
            get { height }
            set { height = newValue }
        }

        func body(content: Content) -> some View {
            content
                .frame(height: max(height, 0), alignment: .bottom)
                .clipped()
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
