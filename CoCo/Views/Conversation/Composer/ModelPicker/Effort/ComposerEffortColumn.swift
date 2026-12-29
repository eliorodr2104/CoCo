#if os(macOS)
import SwiftUI

/// ComposerEffortColumn lists the levels of effort a model takes, beside the models. One capsule marks the chosen level
/// and goes to the next with it. When the levels are those of another model, a light goes over the words that are new.
struct ComposerEffortColumn: View {

    static let width: CGFloat = 116

    private static let rowHeight: CGFloat = 32
    private static let spacing  : CGFloat = 2

    let efforts    : [ReasoningEffort]
    /// Nil beside a model that is not chosen itself.
    let selected   : ReasoningEffort?
    /// Where the arrow keys or the pointer are, while they are in this column.
    let highlighted: ReasoningEffort?
    let provider   : ModelProvider
    /// The model the levels are of, when it is not the chosen one.
    let owner      : String?
    let highlight  : (ReasoningEffort) -> Void
    let choose     : (ReasoningEffort) -> Void

    @State
    private var hasMore: Bool = false

    /// How many times the light was sent over each word.
    @State
    private var sweeps: [ReasoningEffort: Int] = [:]

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Effort")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SidebarInk.quiet)
                        .padding(.horizontal, 10)
                        .frame(height: 20, alignment: .bottom)
                        .padding(.bottom, 2)
                        .accessibilityAddTraits(.isHeader)

                    VStack(spacing: Self.spacing) {
                        ForEach(efforts) { effort in
                            row(effort)
                                .id(effort)
                        }
                    }
                    .background(alignment: .top) { capsule }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            .contentMargins(.top, 4, for: .scrollContent)
            .contentMargins(.bottom, ComposerModelPopover.listBottomInset, for: .scrollContent)
            .onScrollGeometryChange(for: Bool.self, of: ComposerModelPopover.hasMoreBelow) { _, hasMore in
                self.hasMore = hasMore
            }
            .onChange(of: highlighted) {
                if let highlighted { proxy.scrollTo(highlighted) }
            }
        }
        .mask { ComposerModelPopover.scrollFade(isShown: hasMore) }
        .frame(width: Self.width)
        .onChange(of: efforts.map { $0.title(for: provider) }) { old, new in
            guard !reducesMotion else { return }

            for index in EffortLabelDiff.changed(from: old, to: new) {
                sweeps[efforts[index], default: 0] += 1
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(owner.map { "Effort for \($0)" } ?? "Effort")
    }

    @ViewBuilder
    private var capsule: some View {
        if let selected, let index = efforts.firstIndex(of: selected) {
            CoCoRadii.shape(CoCoRadii.control)
                .fill(intensity(of: selected).color(on: theme).opacity(EffortIntensity.tint))
                .frame(height: Self.rowHeight)
                .offset(y: CGFloat(index) * (Self.rowHeight + Self.spacing))
                .animation(reducesMotion ? nil : .spring(duration: 0.32, bounce: 0.18), value: index)
        }
    }

    private func row(_ effort: ReasoningEffort) -> some View {
        let isSelected    = effort == selected
        let isHighlighted = effort == highlighted
        let intensity     = intensity(of: effort)
        let ink           = intensity.ink(in: colorScheme, on: theme)
        // White on a dark panel, and on a light one the level's own colour, or the word would be gone.
        let spark         = colorScheme == .dark ? .white : intensity.color(on: theme)
        let glow          = colorScheme == .dark ? 1 : 0.35
        // A quiet word is see-through, and is that already when the light gives it its colour once more.
        let resting       = isSelected ? ink : colorScheme == .dark ? .white : .black

        return Button {
            choose(effort)
        } label: {
            Text(effort.title(for: provider))
                .fontWeight(.medium)
                .lineLimit(1)
                .modifier(
                    EffortSweep(
                        quiet   : SidebarInk.quiet,
                        ink     : ink,
                        spark   : spark,
                        strength: isSelected ? intensity.strength : 0,
                        glow    : glow,
                        progress: isSelected ? 1 : 0
                    )
                )
                .animation(
                    reducesMotion ? nil : .easeInOut(duration: isSelected ? intensity.duration : 0.2),
                    value: isSelected
                )
                // The colour the word has already, so that only the light is seen to pass.
                .keyframeAnimator(
                    initialValue: 1.0,
                    trigger     : sweeps[effort, default: 0]
                ) { word, progress in
                    word.modifier(
                        EffortSweep(
                            quiet   : resting,
                            ink     : resting,
                            spark   : spark,
                            strength: intensity.strength,
                            glow    : glow,
                            progress: progress
                        )
                    )
                } keyframes: { _ in
                    MoveKeyframe(0)
                    LinearKeyframe(1, duration: intensity.duration, timingCurve: .easeInOut)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: Self.rowHeight, maxHeight: Self.rowHeight, alignment: .leading)
                .background(
                    .quaternary.opacity(isHighlighted && !isSelected ? 0.8 : 0),
                    in: CoCoRadii.shape(CoCoRadii.control)
                )
                .overlay {
                    if isHighlighted, isSelected {
                        CoCoRadii.shape(CoCoRadii.control)
                            .strokeBorder(ink.opacity(0.6), lineWidth: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            if isHovering { highlight(effort) }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func intensity(of effort: ReasoningEffort) -> EffortIntensity {
        EffortIntensity(of: effort, among: efforts)
    }
}
#endif
