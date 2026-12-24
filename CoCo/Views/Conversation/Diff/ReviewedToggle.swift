#if os(macOS)
import SwiftUI

/// Says that the person has looked at a file, with a ring at the end of its line, under the one before: only its hunks
/// say it in words. It holds until the file changes again, and only while the app runs.
struct ReviewedToggle: View {

    let changes: GitChangesViewModel
    let file   : GitFileChange

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @State
    private var isHovered = false

    var body: some View {
        let isReviewed = changes.isReviewed(file)
        let canReview  = changes.canReview(file)
        let progress   = changes.progress(of: file).flatMap { $0.reviewed > 0 && !isReviewed ? $0 : nil }

        Button {
            changes.toggleReviewed(file)
        } label: {
            Image(systemName: isReviewed ? "checkmark.circle.fill" : progress == nil ? "circle" : "circle.lefthalf.filled")
                .font(.system(size: 12))
                .foregroundStyle(
                    isReviewed || progress != nil
                        ? AnyShapeStyle(Color(theme.accentColorName).legible(in: colorScheme, on: theme))
                        : AnyShapeStyle(isHovered ? .secondary : .tertiary)
                )
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canReview)
        .opacity(canReview ? 1 : 0.5)
        .onHover { isHovered = $0 && canReview }
        .help(!canReview ? "Not all of its changes can be shown here, so it cannot be marked as reviewed" : isReviewed ? "Mark as not reviewed" : progress.map { "\($0.reviewed) of \($0.of) parts reviewed. Mark them all" } ?? "Mark this file as reviewed, until it changes again")
        .accessibilityLabel(progress.map { "Reviewed, \($0.reviewed) of \($0.of) parts" } ?? "Reviewed")
        .accessibilityAddTraits(isReviewed ? .isSelected : [])
    }
}
#endif
