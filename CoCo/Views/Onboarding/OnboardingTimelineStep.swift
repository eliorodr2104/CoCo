#if os(macOS)
import SwiftUI

/// Vertical timeline step row with a circular number/checkmark node connected to the next step
/// by an animated vertical linear progress bar that fills top-to-bottom as steps complete.
///
/// Completed steps are neutral; they turn green only once the provider itself is verified.
struct OnboardingTimelineStep<Content: View>: View {

    let number           : Int
    let isCompleted      : Bool
    let isActive         : Bool
    let showsConnector   : Bool
    let isConnectorFilled: Bool
    let isVerified       : Bool
    let bottomSpacing    : CGFloat
    let content          : Content

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    init(
        number           : Int,
        isCompleted      : Bool,
        isActive         : Bool = false,
        showsConnector   : Bool,
        isConnectorFilled: Bool,
        isVerified       : Bool = false,
        bottomSpacing    : CGFloat = 18,
        @ViewBuilder content: () -> Content
    ) {
        self.number            = number
        self.isCompleted       = isCompleted
        self.isActive          = isActive
        self.showsConnector    = showsConnector
        self.isConnectorFilled = isConnectorFilled
        self.isVerified        = isVerified
        self.bottomSpacing     = bottomSpacing
        self.content           = content()
    }

    private var completionColor: Color {
        isVerified ? .green : .primary
    }

    var body: some View {
        HStack(
            alignment: .top,
            spacing  : 12
        ) {
            // Reserves width for the overlay timeline rail without altering intrinsic height.
            Color.clear
                .frame(width: 22, height: 1)

            content
                .frame(
                    maxWidth : .infinity,
                    alignment: .leading
                )
                .padding(.bottom, showsConnector ? bottomSpacing : 0)
        }
        .overlay(alignment: .topLeading) {
            VStack(spacing: 4) {
                nodeBadge

                if showsConnector {
                    connectorTrack
                        .padding(.bottom, 4)
                }
            }
            .frame(width: 22)
        }
    }

    private var nodeBadge: some View {
        ZStack {
            if isCompleted {
                Circle()
                    .fill(completionColor.opacity(0.14))
                    .overlay {
                        Circle()
                            .strokeBorder(completionColor.opacity(0.45), lineWidth: 1)
                    }

                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(completionColor)
            } else if isActive {
                Circle()
                    .fill(Color.primary)

                Text("\(number)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(nsColor: .windowBackgroundColor))
            } else {
                Circle()
                    .fill(Color.primary.opacity(0.08))
                    .overlay {
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                    }

                Text("\(number)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 22, height: 22)
        .animation(progressAnimation, value: isCompleted)
        .animation(progressAnimation, value: isActive)
        .animation(progressAnimation, value: isVerified)
    }

    private var connectorTrack: some View {
        ZStack(alignment: .top) {
            Capsule()
                .fill(Color.primary.opacity(0.12))
                .frame(width: 2)

            Capsule()
                .fill(completionColor.opacity(isVerified ? 1 : 0.55))
                .frame(width: 2)
                .scaleEffect(
                    x     : 1,
                    y     : isConnectorFilled ? 1 : 0,
                    anchor: .top
                )
        }
        .frame(maxHeight: .infinity)
        .animation(progressAnimation, value: isConnectorFilled)
    }

    private var progressAnimation: Animation {
        reducesMotion
            ? .linear(duration: 0.1)
            : .easeInOut(duration: 0.35)
    }
}
#endif
