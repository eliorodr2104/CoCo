#if os(macOS)
import SwiftUI

/// The rounded glass tile of a provider with its logo, drawn from its real state. The welcome stage
/// and the setup screen both use it, so the tile and its logo morph between the two as one object.
struct OnboardingTileSurface: View {

    let provider     : ModelProvider
    let state        : OnboardingTileState
    let side         : CGFloat
    let iconSide     : CGFloat
    /// Stands above its neighbors: a lighter face and a shadow, both neutral.
    let isLifted     : Bool
    /// The tile is a button: its glass follows the pointer.
    let isInteractive: Bool
    let namespace    : Namespace.ID

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.cocoTheme)
    private var theme

    /// How much of the green outline is drawn. A tile that appears already verified starts full.
    @State
    private var lockIn: CGFloat

    init(
        provider     : ModelProvider,
        state        : OnboardingTileState,
        side         : CGFloat,
        iconSide     : CGFloat,
        isLifted     : Bool = false,
        isInteractive: Bool = false,
        namespace    : Namespace.ID
    ) {
        self.provider      = provider
        self.state         = state
        self.side          = side
        self.iconSide      = iconSide
        self.isLifted      = isLifted
        self.isInteractive = isInteractive
        self.namespace     = namespace
        _lockIn = State(initialValue: state == .verified ? 1 : 0)
    }

    private static let lockInDuration = 0.6

    private var isDark: Bool { colorScheme == .dark }

    private var cornerRadius: CGFloat { Self.cornerRadius(side: side) }

    static func cornerRadius(side: CGFloat) -> CGFloat {
        side * 0.235
    }

    private var isLuminous: Bool {
        state == .found || state == .keySaved || state == .unverified
    }

    private var badge: (symbol: String, color: Color)? {
        switch state {
        case .verified:   ("checkmark.circle.fill", .green)
        case .needsLogin: ("exclamationmark.circle.fill", .orange)
        case .failed:     ("xmark.circle.fill", .red)
        case .keySaved:   ("key.circle.fill", .primary)
        case .setUp:      ("clock.fill", .secondary)
        case .pending, .available, .notFound, .found, .notSetUp, .unverified, .checking: nil
        }
    }

    var body: some View {
        plate
            .matchedGeometryEffect(
                id: "onboarding-tile-\(provider.rawValue)",
                in: namespace
            )
            .frame(width: side, height: side)
            .onChange(of: state) { _, newState in
                guard newState == .verified else {
                    lockIn = 0
                    return
                }
                withAnimation(reducesMotion ? .linear(duration: 0.12) : .easeInOut(duration: Self.lockInDuration)) {
                    lockIn = 1
                }
            }
            .animation(.easeOut(duration: reducesMotion ? 0.12 : 0.3), value: state)
    }

    private var plate: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return Color.clear
            .overlay {
                shape.fill(Color.white.opacity(isLifted ? (isDark ? 0.08 : 0.35) : 0))
            }
            .overlay {
                icon
            }
            .overlay {
                // Light from above: the rim is brightest along the top edge.
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            rimColor.opacity(isLuminous ? 0.85 : reducesTransparency ? 0.5 : isLifted ? 0.4 : 0.24),
                            rimColor.opacity(isLuminous ? 0.28 : reducesTransparency ? 0.3 : 0.07),
                        ],
                        startPoint: .top,
                        endPoint  : .bottom
                    ),
                    lineWidth: isLuminous || state == .needsLogin ? 1.25 : 1
                )
            }
            .overlay {
                if state == .checking {
                    OnboardingRimTrace(cornerRadius: cornerRadius)
                }
            }
            .overlay {
                shape
                    .inset(by: 0.75)
                    .trim(from: 0, to: lockIn)
                    .stroke(
                        Color.green.opacity(0.8),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                    )
                    .opacity(lockIn > 0 ? 1 : 0)
            }
            // Around all of it: in a container, whatever is not on the glass ends up under it.
            .liquidGlassSurface(
                in           : shape,
                isInteractive: isInteractive
            )
            // The screens fade as a whole: the glass goes with them instead of dissolving on its own.
            .glassEffectTransition(.identity)
            // On the plate rather than the outer frame, so it travels with the morph. It has an effect
            // of its own, a blank one: the tile's glass would cut it off at the edge while it fades.
            .overlay(alignment: .topTrailing) {
                marker
                    .glassEffect(.identity)
            }
            .background {
                // Behind the glass as well as around it, so the tile is lit from within.
                shape
                    .fill(Color("OnboardingLight"))
                    .blur(radius: side * 0.16)
                    .opacity(glowOpacity)
            }
            .background {
                if isLifted {
                    shadow(of: shape)
                        .transition(.opacity)
                }
            }
    }

    private var icon: some View {
        ProviderIcon(
            provider   : provider,
            size       : iconSide,
            showsBadge : false,
            isResizable: true
        )
        .foregroundStyle(Color.primary)
        .opacity(state == .notFound ? 0.55 : 1)
        // The effect sits inside the frame, so the logo scales with the morph.
        .matchedGeometryEffect(
            id: "onboarding-icon-\(provider.rawValue)",
            in: namespace
        )
        .frame(width: iconSide, height: iconSide)
    }

    /// A tight shadow where the tile leaves the ground and a soft one below it. The tile is cut
    /// out of both, or its glass would darken.
    private func shadow(of shape: RoundedRectangle) -> some View {
        ZStack {
            shape
                .fill(Color.black.opacity(isDark ? 0.5 : 0.14))
                .blur(radius: 3)
                .offset(y: 2)
            shape
                .fill(Color.black.opacity(isDark ? 0.6 : 0.2))
                .blur(radius: side * 0.1)
                .offset(y: side * 0.09)
        }
        .overlay {
            shape.blendMode(.destinationOut)
        }
        .compositingGroup()
    }

    private var rimColor: Color {
        state == .needsLogin ? .orange : .primary
    }

    private var glowOpacity: Double {
        guard isLuminous, !reducesTransparency else { return 0 }
        return isDark ? 0.3 : 0.18
    }

    @ViewBuilder
    private var marker: some View {
        if let badge {
            Image(systemName: badge.symbol)
                .font(.system(size: max(14, side * 0.16), weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color(theme.groundColorName), badge.color)
                .offset(x: side * 0.05, y: -side * 0.05)
                .transition(
                    .opacity.animation(
                        .easeOut(duration: 0.2)
                        .delay(state == .verified && !reducesMotion ? Self.lockInDuration * 0.8 : 0)
                    )
                )
        } else if state == .found || state == .unverified {
            // Not `primary`, which the glass would dim to a gray.
            Circle()
                .fill(isDark ? Color.white : Color.black)
                .frame(width: 7, height: 7)
                .shadow(color: Color.primary.opacity(isDark ? 0.9 : 0.3), radius: 4)
                .padding(side * 0.1)
                .transition(.opacity)
        }
    }
}
#endif
