#if os(macOS)
import SwiftUI

/// The steps that failed and the next message asks about, newest first, in the shoulder over the composer. More
/// than two are read by scrolling. Before that, the one the last turn ended with, to be asked about.
struct FailureStrip: View {

    struct Contents: Equatable {

        let failures: [MessageQuote]
        /// Whether it is only proposed, and not in the message.
        let isOffer : Bool

        /// Nil when `composer` has none.
        @MainActor
        init?(_ composer: ComposerViewModel) {
            let taken = composer.draftQuotes.filter(\.isFailure)
            isOffer   = taken.isEmpty
            failures  = isOffer ? [composer.offeredFailure].compactMap(\.self) : taken
            guard !failures.isEmpty else { return nil }
        }
    }

    let contents: Contents
    let flight  : PieceFlight?
    let onAsk   : () -> Void
    /// Called with the row's frame, in SwiftUI's global space.
    let onEdit  : (MessageQuote, CGRect) -> Void
    let onReveal: (MessageQuote) -> Void
    let onRemove: (MessageQuote) -> Void

    private static let visibleRows = 2

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(contents.failures.reversed()) { failure in
                    FailureRow(
                        failure : failure,
                        flight  : flight,
                        onAsk   : contents.isOffer ? onAsk : nil,
                        onEdit  : { onEdit(failure, $0) },
                        onReveal: { onReveal(failure) },
                        onRemove: { onRemove(failure) }
                    )
                }
            }
        }
        .scrollDisabled(contents.failures.count <= Self.visibleRows)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: CGFloat(min(contents.failures.count, Self.visibleRows)) * FailureRow.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(contents.isOffer ? "What went wrong" : "Failures to look into")
    }
}
#endif
