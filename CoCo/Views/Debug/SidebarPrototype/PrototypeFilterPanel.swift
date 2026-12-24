#if DEBUG && os(macOS)
import SwiftUI

/// The filters: boxes that take light, joined where either will do, and what they come to in a sentence.
struct PrototypeFilterPanel: View {

    /// Four boxes, and the same room on every side of them.
    static let width : CGFloat = 4 * (PrototypeFilterBoxes.box.width + PrototypeFilterBoxes.gap) - PrototypeFilterBoxes.gap + 2 * margin
    static let height: CGFloat = top + 2 * (titleHeight + PrototypeFilterBoxes.height + spacing) + PrototypePeriodBar.height + margin + footer

    /// Second-rank words. The system's secondary is under 4.5:1 on this glass.
    static let quiet = Color.primary.opacity(0.74)

    /// `color` on the panel's glass, which is lighter than any ground of the theme when it is dark, and has the grey of
    /// the boxes on it when it is not.
    static func ink(
        _ color       : Color,
        in colorScheme: ColorScheme,
        on theme      : CoCoTheme
    ) -> Color {
        let isDark = colorScheme == .dark
        return color.legible(in: colorScheme, on: theme).mix(with: isDark ? .white : .black, by: isDark ? 0.36 : 0.12)
    }

    private static let margin     : CGFloat = 14
    private static let top        : CGFloat = 10
    private static let titleHeight: CGFloat = 22
    private static let spacing    : CGFloat = 4
    private static let footer     : CGFloat = 50

    let model  : PrototypeSidebarModel
    let isStill: Bool

    @FocusState
    private var isFocused: Bool

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(PrototypeFilterValue.boxed) { group in
                    title(group.title)
                        .frame(height: Self.titleHeight)
                    PrototypeFilterBoxes(values: group.values, model: model, isStill: isStill, choose: choose)
                        // Each has half a gap on both sides.
                        .padding(.horizontal, -PrototypeFilterBoxes.gap / 2)
                        .padding(.bottom, Self.spacing)
                }
                HStack(spacing: 12) {
                    title("Last active")
                    PrototypePeriodBar(model: model, isStill: isStill, choose: choose)
                }
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, Self.top)
            .padding(.bottom, Self.margin)

            summary
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return, .space], action: handle)
        .onAppear { isFocused = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Filters")
    }

    private func title(_ words: String) -> some View {
        Text(words)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Self.quiet)
            .accessibilityAddTraits(.isHeader)
    }

    /// What the filter does, or would do with the highlighted value.
    private var summary: some View {
        let shown = model.preview ?? model.filter

        return VStack(spacing: 1) {
            MetalBlurText(
                shown.phrase,
                font      : .systemFont(ofSize: 12, weight: .semibold),
                textColor : .primary,
                duration  : 0.42,
                fillsWidth: true
            )
            // Cut in the middle when it is very long.
            .help(shown.phrase)

            HStack(spacing: 8) {
                Text("\(model.count(shown)) of \(model.chatCount)")
                    .foregroundStyle(Self.quiet)
                    .accessibilityLabel("\(model.count(shown)) of \(model.chatCount) chats")
                if !model.hiddenWaiting.isEmpty {
                    waiting.transition(.opacity)
                }
                Spacer(minLength: 0)
                if model.filter.count > 0 {
                    Button {
                        withAnimation(settling) { model.clear() }
                    } label: {
                        Text("Clear").foregroundStyle(Self.ink(Color(theme.accentColorName), in: colorScheme, on: theme))
                    }
                    .controlSize(.small)
                }
            }
            .font(.system(size: 11).monospacedDigit())
            .frame(height: 20)
        }
        .padding(.horizontal, Self.margin)
        .frame(height: Self.footer)
        // The shade the provider popup lays under what does not move.
        .background(colorScheme == .dark ? Color.black.opacity(0.3) : Color.primary.opacity(0.045))
    }

    /// A filter never hides that somebody waits for the person. With the panel shut, the sidebar says it.
    private var waiting: some View {
        let count = model.hiddenWaiting.count
        let color = Self.ink(.orange, in: colorScheme, on: theme)

        return Button {
            withAnimation(settling) { model.revealWaiting() }
        } label: {
            HStack(spacing: 3) {
                PrototypeNode(reach: .waiting, color: color)
                Text(count == 1 ? "1 hidden chat needs you" : "\(count) hidden chats need you")
                    .fontWeight(.medium)
                    .foregroundStyle(color)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Show them among the others")
    }

    // MARK: Choosing

    private var settling: Animation {
        isStill ? .easeOut(duration: 0.12) : .spring(duration: 0.38, bounce: 0.26)
    }

    private func choose(_ value: PrototypeFilterValue) {
        withAnimation(settling) { model.choose(value) }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        let step: (across: Int, down: Int)
        switch press.key {
            case .leftArrow : step = (-1, 0)
            case .rightArrow: step = (1, 0)
            case .upArrow   : step = (0, -1)
            case .downArrow : step = (0, 1)
            default:
                guard let value = model.highlighted else { return .ignored }

                choose(value)
                return .handled
        }
        model.highlight(PrototypeFilterValue.next(to: model.highlighted, across: step.across, down: step.down))
        return .handled
    }
}
#endif
