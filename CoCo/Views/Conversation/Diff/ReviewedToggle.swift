#if os(macOS)
import SwiftUI

/// Says that the person has looked at a file. It holds until the file changes again, and only while the app runs.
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
        let progress   = changes.progress(of: file).flatMap { $0.reviewed > 0 && !isReviewed ? $0 : nil }

        Button {
            changes.toggleReviewed(file)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isReviewed ? "checkmark.circle.fill" : progress == nil ? "circle" : "circle.lefthalf.filled")
                    .foregroundStyle(isReviewed || progress != nil ? AnyShapeStyle(Color(theme.accentColorName).legible(in: colorScheme)) : AnyShapeStyle(.tertiary))
                Text(progress.map { "\($0.reviewed)/\($0.of)" } ?? "Reviewed")
                    .foregroundStyle(isReviewed || isHovered ? .primary : .secondary)
            }
            .font(.system(size: 11.5))
            .fixedSize()
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(isReviewed ? "Mark as not reviewed" : progress.map { "\($0.reviewed) of \($0.of) parts reviewed. Mark them all" } ?? "Mark this file as reviewed, until it changes again")
        .accessibilityLabel(progress.map { "Reviewed, \($0.reviewed) of \($0.of) parts" } ?? "Reviewed")
        .accessibilityAddTraits(isReviewed ? .isSelected : [])
    }
}
#endif
