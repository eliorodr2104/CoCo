#if os(macOS)
import SwiftUI

/// Welcome stage: every provider standing directly in the light, three large ones above a luminous
/// horizon and five smaller ones below it on the same outer edges, with the title underneath.
struct OnboardingWelcomeView: View {

    let viewModel     : OnboardingViewModel
    let metrics       : OnboardingWelcomeMetrics
    let arrival       : OnboardingArrival
    /// Shows the status line at once when the arrival is skipped or motion is reduced.
    let isInstant     : Bool
    let descent       : OnboardingDescent
    /// The tile coming back from the detail screen is still on its way.
    let isLanding     : Bool
    let namespace     : Namespace.ID
    let onHover       : (ModelProvider) -> Void
    let onSelect      : (ModelProvider) -> Void
    let onPlacement   : (OnboardingPlacement) -> Void

    /// The provider the status line describes; `nil` shows the overall summary.
    let statusProvider: ModelProvider?

    var body: some View {
        VStack(spacing: 24) {
            stage
                .onGeometryChange(for: OnboardingPlacement.self) { proxy in
                    OnboardingPlacement(proxy)
                } action: { placement in
                    onPlacement(placement)
                }

            titleBlock
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Stage

    private var stage: some View {
        VStack(spacing: metrics.horizonGap) {
            row(
                OnboardingViewModel.primaryProviders,
                side     : metrics.primarySide,
                iconSide : metrics.primaryIcon,
                labelSize: metrics.primaryLabel - 3,
                // The line passes behind these tiles.
                range    : (metrics.primaryTop - metrics.horizonOffset)
                    ... (metrics.primaryTop + metrics.primarySide * 0.75 - metrics.horizonOffset)
            )

            Color.clear
                .frame(width: metrics.span, height: metrics.horizonHeight)

            VStack(spacing: metrics.secondaryRowGap) {
                row(
                    OnboardingViewModel.secondaryProviders,
                    side     : metrics.secondarySide,
                    iconSide : metrics.secondaryIcon,
                    labelSize: metrics.secondaryLabel - 3,
                    spacing  : metrics.secondaryPairSpacing,
                    // The line stops just above these, so its glow reaches them as it slows down.
                    range    : -56 ... -6
                )

                row(
                    OnboardingViewModel.apiProviders,
                    side     : metrics.secondarySide,
                    iconSide : metrics.secondaryIcon,
                    labelSize: metrics.secondaryLabel - 3,
                    range    : -40 ... -2
                )
            }
        }
        .padding(.horizontal, metrics.horizontalPadding)
        .padding(.vertical, metrics.verticalPadding)
        .background(alignment: .top) {
            OnboardingHorizon(
                sagitta  : metrics.horizonHeight,
                descent  : descent,
                isSettled: arrival == .settled
            )
            .padding(.top, metrics.horizonOffset)
        }
    }

    /// A tile rises from its place, never while it is still on its way there.
    private var canLift: Bool {
        arrival == .settled && !isLanding
    }

    private func row(
        _ providers: [ModelProvider],
        side       : CGFloat,
        iconSide   : CGFloat,
        labelSize  : CGFloat,
        spacing    : CGFloat? = nil,
        range      : ClosedRange<CGFloat>
    ) -> some View {
        // One pass for the row's glass. Without spacing, neighboring tiles never flow together.
        GlassEffectContainer(spacing: 0) {
            HStack(
                spacing: spacing ?? metrics.spacing(
                    side : side,
                    count: providers.count
                )
            ) {
                ForEach(providers, id: \.self) { provider in
                    OnboardingProviderTile(
                        provider : provider,
                        state    : viewModel.tileState(for: provider),
                        isFocused: canLift && viewModel.focusedProvider == provider,
                        side     : side,
                        iconSide : iconSide,
                        labelSize: labelSize,
                        namespace: namespace,
                        onHover  : { onHover(provider) },
                        action   : { onSelect(provider) }
                    )
                }
            }
        }
        .frame(width: metrics.span)
        .modifier(exposure(over: range, shadow: 0.2))
    }

    // MARK: - Title

    private var titleBlock: some View {
        let hasStatus = arrival == .settled
        let status    = statusText

        return VStack(spacing: 8) {
            Text("Welcome to CoCo")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .modifier(exposure(over: -10 ... -0.5, shadow: 0))

            ZStack {
                if hasStatus {
                    Text(status)
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .id(status)
                        .transition(isInstant ? AnyTransition.opacity : AnyTransition(.blurReplace))
                }
            }
            .frame(height: 20)
            .animation(.easeOut(duration: isInstant ? 0.12 : 0.28), value: status)
            .animation(.easeOut(duration: isInstant ? 0.12 : 0.3), value: hasStatus)
        }
        .onboardingColumn(alignment: .center)
    }

    private var statusText: String {
        if let statusProvider {
            return viewModel.statusText(for: statusProvider)
        }
        return viewModel.discoveryByProvider.isEmpty && viewModel.isScanning
            ? "Looking for agents on this Mac…"
            : viewModel.headlineText
    }

    // MARK: - Light

    private func exposure(
        over range: ClosedRange<CGFloat>,
        shadow    : Double
    ) -> OnboardingExposure {
        OnboardingExposure(
            descent  : descent,
            range    : range,
            shadow   : shadow,
            isSettled: arrival == .settled
        )
    }
}
#endif
