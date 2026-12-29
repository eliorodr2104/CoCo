#if os(macOS)
import AppKit
import SwiftUI

/// The bar under every onboarding screen: how far along the user is, and the one button that moves
/// on. `OnboardingView` keeps a single one in place while the screens change above it, so nothing
/// in it changes size or position.
struct OnboardingFooter: View {

    let viewModel  : OnboardingViewModel
    /// Off on the welcome screen, which has no other lines to go with it.
    let showsDivider: Bool
    /// Off on the welcome screen, where Return opens the focused provider instead.
    let usesReturnKey: Bool
    let onAction   : (OnboardingFooterAction) -> Void

    /// Fits the longest title, so the button is equally wide on every screen.
    private static let titleWidth: CGFloat = 116
    /// Between the buttons, and as far as their glass reaches for each other: they part as one drop
    /// and are two clean pills at rest.
    private static let buttonSpacing: CGFloat = 12

    @Namespace
    private var glassNamespace

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    var body: some View {
        HStack(spacing: 12) {
            stageIndicator

            Spacer(minLength: 12)

            buttons
        }
        .onboardingColumn()
        .frame(height: OnboardingLayout.footerHeight)
        .overlay(alignment: .top) {
            Divider()
                .opacity(showsDivider ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: showsDivider)
        }
    }

    /// One pill, which splits in two while there is something to cancel and closes up again. The
    /// prominent one never moves: the other comes out of its leading edge.
    private var buttons: some View {
        let action    = viewModel.footerAction
        let isEnabled = viewModel.isFooterActionEnabled
        let canCancel = viewModel.canCancelFooterAction

        return GlassEffectContainer(spacing: Self.buttonSpacing) {
            HStack(spacing: Self.buttonSpacing) {
                if canCancel {
                    glass(
                        Button(action: viewModel.cancelFooterAction) {
                            Text("Cancel")
                                .foregroundStyle(Color.primary)
                        },
                        id         : "cancel",
                        isProminent: false
                    )
                    .transition(.opacity)
                }

                glass(
                    Button {
                        onAction(action)
                    } label: {
                        Text(action.title)
                            .contentTransition(.opacity)
                            .frame(width: Self.titleWidth)
                            .animation(.easeOut(duration: 0.16), value: action)
                    }
                    .disabled(!isEnabled)
                    .keyboardShortcut(usesReturnKey ? .defaultAction : nil),
                    id         : "primary",
                    isProminent: true
                )
                .animation(.easeOut(duration: 0.16), value: isEnabled)
            }
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .animation(splitAnimation(isSplitting: canCancel), value: canCancel)
    }

    /// Closing up has no long tail: the rest of the drop would show through the pill it is back in.
    private func splitAnimation(isSplitting: Bool) -> Animation {
        if reducesMotion { return .linear(duration: 0.12) }
        return isSplitting
            ? .spring(response: 0.38, dampingFraction: 0.82)
            : .easeInOut(duration: 0.18)
    }

    /// `button` on glass, or solid with Reduce Transparency.
    @ViewBuilder
    private func glass(
        _ button   : some View,
        id         : String,
        isProminent: Bool
    ) -> some View {
        switch (reducesTransparency, isProminent) {
        case (true, true):  button.buttonStyle(.borderedProminent)
        case (true, false): button.buttonStyle(.bordered).tint(.primary)
        case (false, true):
            button
                .buttonStyle(.glassProminent)
                .glassEffectID(id, in: glassNamespace)
        case (false, false):
            button
                .buttonStyle(.glass)
                // Clear, or the glass would take the accent and look like the main action.
                .tint(.clear)
                .glassEffectID(id, in: glassNamespace)
                .glassEffectTransition(reducesMotion ? .materialize : .matchedGeometry)
        }
    }

    private var stageIndicator: some View {
        let current = viewModel.currentStage

        return HStack(spacing: 10) {
            OnboardingStageProgress(current: current)

            MetalBlurText(
                current.title,
                font     : .systemFont(
                    ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize,
                    weight: .medium
                ),
                textColor: Color.secondary,
                duration : 0.42
            )
            .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stage \(current.rawValue + 1) of \(OnboardingViewModel.Stage.allCases.count), \(current.title). \(viewModel.completedStageCount) completed.")
    }
}
#endif
