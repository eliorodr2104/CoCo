#if os(macOS)
import SwiftUI

/// The messages waiting to leave: closed, the next one and how many come after it; open, up to five rows
/// uncovered by the composer's glass as its shoulder rises, and the rest by scrolling.
struct OutgoingStrip: View {

    nonisolated static let visibleRows = 5

    let messages: [OutgoingMessage]
    /// Steered messages already in the glass, whose row may still be here while the shoulder closes.
    let takenIDs: [UUID]

    @Binding
    var isOpen: Bool

    let onSendNow: (UUID) -> Void
    let onDrop   : (UUID) -> Void
    let onEdit   : (UUID) -> Void
    /// Gives a queued message another place, counted within the queue.
    let onMove   : (UUID, Int) -> Void

    private static let space = "outgoing"

    @State
    private var reorder: OutgoingReorder?

    @State
    private var scroll = ScrollPosition(edge: .top)

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var animation: Animation? {
        reducesMotion ? nil : ComposerBar.stripAnimation
    }

    private var isExpanded: Bool {
        isOpen && messages.count > 1
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    row(message, at: index)
                }
            }
            .coordinateSpace(.named(Self.space))
        }
        .scrollPosition($scroll)
        .scrollDisabled(!isExpanded || messages.count <= Self.visibleRows)
        .scrollIndicators(isExpanded ? .automatic : .hidden)
        .scrollBounceBehavior(.basedOnSize)
        .modifier(Shade(height: Self.height(of: messages.count, isExpanded: isExpanded)))
        .background {
            OutsideDismissal(isActive: isExpanded) {
                isOpen = false
            }
        }
        .animation(animation, value: isExpanded)
        .animation(animation, value: messages.map(\.id))
        .onChange(of: messages.map(\.id)) {
            // The turn may have taken one while it was being dragged.
            reorder = nil
            if messages.count < 2 {
                isOpen = false
            }
        }
        .onChange(of: isExpanded) {
            if !isExpanded {
                reorder = nil
                withAnimation(animation) {
                    scroll.scrollTo(edge: .top)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Waiting messages")
    }

    nonisolated static func height(
        of count  : Int,
        isExpanded: Bool
    ) -> CGFloat {
        CGFloat(isExpanded ? min(count, visibleRows) : min(count, 1)) * ComposerTab.height
    }

    private func row(
        _ message: OutgoingMessage,
        at index : Int
    ) -> some View {
        let isLifted = reorder?.id == message.id
        let offset   = reorder?.offset(of: index) ?? 0

        return OutgoingRow(
            message  : message,
            others   : index == 0 ? messages.count - 1 : 0,
            isOpen   : isExpanded,
            onToggle : { isOpen.toggle() },
            onSendNow: { onSendNow(message.id) },
            onDrop   : { onDrop(message.id) },
            onEdit   : { onEdit(message.id) }
        )
        .modifier(ComposerTab())
        .background {
            if isLifted {
                Color(theme.surfaceColorName)
                    .mix(with: .primary, by: colorScheme == .dark ? 0.18 : 0.06)
                    .padding(.horizontal, ComposerBodyShape.shoulderInset)
            }
        }
        .opacity(takenIDs.contains(message.id) ? 0 : 1)
        .animation(nil, value: takenIDs)
        .offset(y: offset)
        // The row in hand follows the pointer; the others make room.
        .animation(isLifted ? nil : animation, value: offset)
        .zIndex(isLifted ? 1 : 0)
        .gesture(reordering(message, at: index), isEnabled: canMove(message))
        .contextMenu {
            menu(for: message, at: index)
        }
        .accessibilityHidden(!isExpanded && index > 0)
        .transition(.asymmetric(insertion: .opacity, removal: message.isSteered ? .identity : .opacity))
    }

    // MARK: - Order

    private var steeredCount: Int {
        messages.count { $0.isSteered }
    }

    private func canMove(_ message: OutgoingMessage) -> Bool {
        isExpanded && !message.isSteered && messages.count - steeredCount > 1
    }

    /// A gesture of the list's own, not a system drag: files over the composer never meet it.
    private func reordering(
        _ message: OutgoingMessage,
        at index : Int
    ) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { drag in
                var next = reorder ?? OutgoingReorder(
                    id    : message.id,
                    origin: index,
                    range : steeredCount...(messages.count - 1)
                )
                guard next.id == message.id else { return }

                next.travel = drag.translation.height
                reorder     = next
            }
            .onEnded { _ in
                guard let reorder, reorder.id == message.id else { return }

                withAnimation(animation) {
                    onMove(message.id, reorder.target - steeredCount)
                    self.reorder = nil
                }
            }
    }

    @ViewBuilder
    private func menu(
        for message: OutgoingMessage,
        at index   : Int
    ) -> some View {
        Button("Send Now") { onSendNow(message.id) }
        Button("Edit") { onEdit(message.id) }
        if !message.isSteered {
            let place = index - steeredCount
            Button("Move Up") { onMove(message.id, place - 1) }
                .disabled(place == 0)
            Button("Move Down") { onMove(message.id, place + 1) }
                .disabled(index == messages.count - 1)
        }
        Divider()
        Button("Remove", role: .destructive) { onDrop(message.id) }
    }

    /// Uncovers the list from the top, frame by frame, so the glass can follow its height.
    private struct Shade: ViewModifier, Animatable {

        var height: CGFloat

        nonisolated var animatableData: CGFloat {
            get { height }
            set { height = newValue }
        }

        func body(content: Content) -> some View {
            content
                .frame(height: max(height, 0), alignment: .top)
                .clipped()
        }
    }
}
#endif
