#if os(macOS)
import SwiftUI

/// How full the session's context is: an empty ring when it is not known, a dot in it when only the tokens are, an
/// arc when their share is.
struct ContextRing: View {

    let context: SessionUsage.Context
    /// The plan is nearly used up, which a dot beside the ring says.
    var warnsOfPlan = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let fraction = context.fraction ?? 0

        Circle()
            .stroke(.primary.opacity(0.18), lineWidth: 2)
            .overlay {
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(Self.color(at: fraction, in: colorScheme, on: theme), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reducesMotion ? nil : .easeOut(duration: 0.35), value: fraction)
            }
            .overlay {
                if case .tokens = context {
                    Circle()
                        .fill(.primary.opacity(0.75))
                        .frame(width: 4, height: 4)
                }
            }
            .padding(1)
            .frame(width: 15, height: 15)
            .overlay(alignment: .topTrailing) {
                if warnsOfPlan {
                    Circle()
                        .fill(Color.orange.legible(in: colorScheme, on: theme))
                        .frame(width: 5, height: 5)
                        .offset(x: 5, y: -2)
                }
            }
    }

    static func color(
        at fraction: Double,
        in scheme  : ColorScheme,
        on theme   : CoCoTheme
    ) -> Color {
        switch fraction {
        case 0.95...: Color.red.legible(in: scheme, on: theme)
        case 0.80...: Color.orange.legible(in: scheme, on: theme)
        default:      .primary.opacity(0.75)
        }
    }
}
#endif
