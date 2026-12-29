#if os(macOS)
import SwiftUI

/// A bar of glass to type in, as the system's Spotlight has it.
///
/// It is the bar alone for as long as there is nothing to go with it. `items` and `extra` come out from under the bar, in
/// the same glass, and go back. The field keeps the keyboard all along: ↑ and ↓ go through the items, ↩ takes one, and Esc
/// is `onDismiss`. Whoever shows it has the focus, and so says when it comes, and what happens once it is gone.
///
/// It may fade, and is never to be scaled: AppKit is given the height of the field over again at each step of that, rounded to
/// the pixels it has then, and refuses it.
struct SpotlightPalette: View {

    static let barHeight: CGFloat = 48

    private static let fieldHeight: CGFloat = 22

    /// A capsule while there is only the bar.
    private static let shape = CoCoRadii.shape(barHeight / 2)
    private static let inset = ComposerPopoverRowStyle.inset
    /// The rows that are seen at once. The others are scrolled to.
    private static let shownRows = 8
    /// The other ↩, beside the digits.
    private static let enter = KeyEquivalent("\u{3}")

    @Binding
    var text: String

    let focus     : FocusState<Bool>.Binding
    let symbolName: String
    let prompt    : String
    /// What the field is for, to VoiceOver.
    let label     : String
    var hint      : SpotlightHint?
    var items     : [SpotlightItem] = []
    /// Whatever else there is to show, under the items.
    var extra     : AnyView?
    /// ↩, or a click on an item. Nil when there is none to take.
    let onSubmit  : (SpotlightItem?) -> Void
    let onDismiss : () -> Void

    @State
    private var chosenID: SpotlightItem.ID?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// The first, until the arrows go to another one.
    private var selected: SpotlightItem? { items.first { $0.id == chosenID } ?? items.first }

    var body: some View {
        VStack(spacing: 0) {
            bar
            if !items.isEmpty || extra != nil {
                VStack(alignment: .leading, spacing: 0) {
                    Divider()
                        .padding(.horizontal, 10)
                        .padding(.bottom, Self.inset)
                    if !items.isEmpty { list }
                    extra
                }
                .padding([.horizontal, .bottom], Self.inset)
                .transition(.opacity)
            }
        }
        .clipShape(Self.shape)
        .liquidGlassSurface(in: Self.shape, tint: ComposerBox.glassTint(theme))
        // Whoever shows it says how it comes. The glass would have a motion of its own besides.
        .glassEffectTransition(.identity)
        // Not for each other count: with more rows than are seen at once the bar is as high as it was.
        .animation(reducesMotion ? nil : .smooth(duration: 0.22), value: listHeight)
        .animation(reducesMotion ? nil : .smooth(duration: 0.22), value: extra != nil)
        .onExitCommand(perform: onDismiss)
        .onChange(of: text) { chosenID = nil }
        .onChange(of: items.count) {
            if !text.isEmpty, !items.isEmpty { say(items.count == 1 ? "1 result" : "\(items.count) results") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var bar: some View {
        HStack(spacing: 11) {
            Image(systemName: symbolName)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color(ComposerBox.quietLabel))
                .frame(width: 22)
                .accessibilityHidden(true)
            TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(Color(ComposerBox.quietLabel)))
                .textFieldStyle(.plain)
                .font(.system(size: 18))
                .foregroundStyle(Color.primary)
                .autocorrectionDisabled()
                .focused(focus)
                // `onSubmit` would have the items there were as the field got the keyboard, and not those that are shown.
                .onKeyPress(keys: [.upArrow, .downArrow, .return, Self.enter]) { press($0.key) }
                .accessibilityHint(hint?.words ?? "")
                .frame(height: Self.fieldHeight)
            if let hint {
                HStack(spacing: 4) {
                    if hint.isWarning {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                    }
                    Text(verbatim: hint.words)
                }
                .font(.system(size: 12.5).monospacedDigit())
                .foregroundStyle(hint.isWarning ? Color.primary : Color(ComposerBox.quietLabel))
                .fixedSize()
                .accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 16)
        .frame(height: Self.barHeight)
    }

    private var list: some View {
        let selectedID = selected?.id

        return ScrollViewReader { reader in
            ScrollView {
                // Only the rows in sight, each by its place: with every key that is typed there are other items, and a row that
                // is there takes the next one for much less than it costs to make another.
                LazyVStack(spacing: 0) {
                    ForEach(items.enumerated(), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 0) {
                            if let heading = item.heading {
                                Text(heading)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color(ComposerBox.quietLabel))
                                    .padding(.horizontal, 10)
                                    .frame(height: SpotlightRow.headingHeight)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            SpotlightRow(item: item, isSelected: item.id == selectedID) { onSubmit(item) }
                        }
                    }
                }
                // The bar grows around them. With its animation each of their words would be drawn anew at every step of that, on
                // its way from what it was.
                .transaction { $0.animation = nil }
            }
            .scrollBounceBehavior(.basedOnSize)
            // The arrows alone set it: the pointer is over a row that is in sight.
            .onChange(of: chosenID) {
                if let index = items.firstIndex(where: { $0.id == selected?.id }) { reader.scrollTo(index) }
            }
        }
        .frame(maxHeight: listHeight)
    }

    private var listHeight: CGFloat {
        CGFloat(min(items.count, Self.shownRows)) * SpotlightRow.height
            + CGFloat(items.count { $0.heading != nil }) * SpotlightRow.headingHeight
    }

    private func press(_ key: KeyEquivalent) -> KeyPress.Result {
        // An input method has them for its own list.
        let editor = NSApplication.shared.keyWindow?.firstResponder as? NSTextView
        guard editor?.hasMarkedText() != true else { return .ignored }

        switch key {
        case .upArrow:
            return move(by: -1)
        case .downArrow:
            return move(by: 1)
        default:
            onSubmit(selected)
            return .handled
        }
    }

    private func move(by step: Int) -> KeyPress.Result {
        guard let index = items.firstIndex(where: { $0.id == selected?.id }) else { return .ignored }

        let item = items[min(max(index + step, 0), items.count - 1)]
        chosenID = item.id
        say([item.title, item.detail].filter { !$0.isEmpty }.joined(separator: ", "))
        return .handled
    }

    /// The keyboard stays in the field, so VoiceOver would not hear of what goes on under it.
    private func say(_ words: String) {
        AccessibilityNotification.Announcement(words).post()
    }
}
#endif
