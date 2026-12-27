#if os(macOS)
import SwiftUI

/// The toolbar and what opens out of it, all in one glass at a moment of its opening: a pill to search in that has
/// the filters' button in it, a drop for a new chat, and the panel. There is one of each and no copies, so what
/// comes apart is the glass itself. Over the project's files the pill searches those, and has the button that shows the
/// hidden ones where the filters' was.
struct SidebarToolbar: View, Animatable {

    /// Between two pieces at rest, and how near they have to be to melt.
    nonisolated static let gap: CGFloat = 10

    private nonisolated enum Piece: Hashable, Sendable {

        case pill
        case filter
        case newChat
        case panel
    }

    var progress: CGFloat
    /// How far it went from the chats to the files.
    var files   : CGFloat

    let morph     : SidebarFilterMorph
    let isStill   : Bool
    let showsFiles: Bool
    /// The project's files; nil when it has no folder.
    let tree      : FileTreeModel?
    let onNewChat : () -> Void
    /// Opens the first file that was found.
    let onSubmit  : () -> Void
    let onOpen    : () -> Void
    let onClose   : () -> Void

    @Bindable
    var model: SidebarViewModel

    @FocusState
    private var isFocused: Bool

    @Namespace
    private var glass

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(progress, files) }
        set { (progress, files) = (newValue.first, newValue.second) }
    }

    private var query: Binding<String> {
        guard showsFiles else { return $model.filter.query }

        return Binding(get: { tree?.query ?? "" }, set: { tree?.query = $0 })
    }

    var body: some View {
        // Without motion the panel is where it opens from the start, and fades in.
        let pose = morph.pose(at: isStill ? 1 : progress)
        let bar  = morph.pose(at: progress, files: files)

        GlassEffectContainer(spacing: Self.gap) {
            ZStack(alignment: .topLeading) {
                SidebarToolbarButton(title: "New chat", symbol: "square.and.pencil", action: onNewChat)
                    .opacity(1 - min(files * 2, 1))
                    .place(bar.newChat)
                    .liquidGlassSurface(in: Capsule().inset(by: bar.drowned))
                    .glassEffectID(Piece.newChat, in: glass)
                    .offset(x: bar.newChat.minX, y: bar.newChat.minY)
                    .disabled(showsFiles)
                    .accessibilityHidden(showsFiles)

                search
                    // The button is in the pill until it leaves it.
                    .padding(.trailing, max(bar.pill.maxX - bar.filter.minX, 0))
                    .place(bar.pill)
                    .liquidGlassSurface(in: Capsule())
                    .glassEffectID(Piece.pill, in: glass)
                    .offset(x: bar.pill.minX, y: bar.pill.minY)

                trailingButton
                    .place(bar.filter)
                    .liquidGlassSurface(in: Capsule().inset(by: bar.sunk))
                    .glassEffectID(Piece.filter, in: glass)
                    .offset(x: bar.filter.minX, y: bar.filter.minY)

                if model.showsFilters {
                    panel(pose)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// The same button for both, which only changes its sign.
    private var trailingButton: SidebarToolbarButton {
        guard !showsFiles else {
            let showsHidden = tree?.showsHidden == true
            return SidebarToolbarButton(
                title : showsHidden ? "Leave out hidden files" : "Show hidden files",
                symbol: showsHidden ? "eye" : "eye.slash",
                isOn  : showsHidden
            ) {
                tree?.showsHidden.toggle()
            }
        }

        return SidebarToolbarButton(
            title : model.isFilterOpen ? "Close the filters" : "Filter chats",
            symbol: "line.3.horizontal.decrease",
            count : model.filter.count,
            isOn  : model.isFilterOpen || model.filter.count > 0
        ) {
            if model.isFilterOpen {
                onClose()
            } else {
                isFocused = false
                onOpen()
            }
        }
    }

    private func panel(_ pose: SidebarFilterMorph.Pose) -> some View {
        let outline = SidebarGlassOutline(
            frame : pose.glass.offsetBy(dx: -morph.panel.minX, dy: -morph.panel.minY),
            radius: pose.radius
        )
        return SidebarFilterPanel(model: model, isStill: isStill)
            .opacity(pose.content)
            .place(morph.panel)
            .clipShape(outline)
            .liquidGlassSurface(in: outline)
            .glassEffectID(Piece.panel, in: glass)
            // It is born inside the button, and goes back in there: `morph` has the whole way.
            .glassEffectTransition(.identity)
            .opacity(isStill ? progress : 1)
            .offset(x: morph.panel.minX, y: morph.panel.minY)
            .allowsHitTesting(progress > 0.9)
            .transition(.identity)
    }

    private var search: some View {
        let name = showsFiles ? "Search files" : "Search chats"

        return HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(name, text: query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($isFocused)
                .focusEffectDisabled()
                .onChange(of: model.searchFocusRequest) { isFocused = true }
                .accessibilityLabel(name)
                .onSubmit { if showsFiles { onSubmit() } }
                .onExitCommand {
                    if model.isFilterOpen {
                        onClose()
                    } else if query.wrappedValue.isEmpty {
                        isFocused = false
                    } else {
                        query.wrappedValue = ""
                    }
                }
            if !query.wrappedValue.isEmpty {
                Button("Clear the search", systemImage: "xmark.circle.fill") {
                    query.wrappedValue = ""
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.14), value: query.wrappedValue.isEmpty)
        .disabled(showsFiles && tree == nil)
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(maxHeight: .infinity)
        .contentShape(Capsule())
        .onTapGesture { isFocused = true }
    }
}

private extension View {

    /// The size of `rect`, with what does not fit cut and not pushed out.
    func place(_ rect: CGRect) -> some View {
        frame(width: max(rect.width, 0), height: max(rect.height, 0), alignment: .topLeading)
    }
}
#endif
