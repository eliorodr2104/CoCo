#if os(macOS)
import SwiftUI

/// The sign of what the update is at. One turns into the next, and a signature that proves good takes the accent first
/// and changes its shape only then, for both to be seen.
struct UpdateSymbol: View {

    private static let blush  = 0.6

    let name : String
    let color: Color

    @State
    private var shown: String?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        Image(systemName: shown ?? name)
            .contentTransition(reducesMotion ? .opacity : .symbolEffect(.replace))
            .foregroundStyle(color)
            .animation(.easeInOut(duration: reducesMotion ? 0.15 : Self.blush), value: color)
            .task(id: name) {
                guard let shown, shown != name else { return self.shown = name }

                if shown == UpdateMontagePhase.shield, !reducesMotion {
                    try? await Task.sleep(for: .seconds(Self.blush + 0.1))
                    guard !Task.isCancelled else { return }
                }
                withAnimation(reducesMotion ? .linear(duration: 0.15) : .snappy(duration: 0.35)) { self.shown = name }
            }
    }
}
#endif
