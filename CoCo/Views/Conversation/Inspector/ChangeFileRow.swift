#if os(macOS)
import SwiftUI

/// A changed file on the tree. A press opens its lines over the chat, and another one closes them.
struct ChangeFileRow: View {

    static let height: CGFloat = 30

    let change      : GitFileChange
    /// For a file that no folder's name is over.
    let showsFolder : Bool
    /// Its lines are open.
    let isShown     : Bool
    let isReviewed  : Bool
    /// How many of its hunks are, when some are and some are not.
    let progress    : (reviewed: Int, of: Int)?
    let isLast      : Bool
    let onHover     : (Bool) -> Void
    let onPress     : (_ words: @escaping () -> QuoteOrigin?) -> Void

    var body: some View {
        HStack(spacing: 0) {
            TreeRail(kind: .leaf(isLast: isLast))

            DiffLink(action: onPress) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(change.name)
                        .font(.system(size: 13, weight: isShown ? .semibold : .regular))
                        .foregroundStyle(isReviewed && !isShown ? .secondary : .primary)
                        .truncationMode(.middle)
                        .layoutPriority(1)
                    if showsFolder, !change.folder.isEmpty {
                        Text(change.folder)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .truncationMode(.head)
                    }
                    if isReviewed {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    } else if let progress, progress.reviewed > 0 {
                        Text("\(progress.reviewed)/\(progress.of)")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    FileFacts(change: change)
                }
                .lineLimit(1)
                .frame(height: Self.height)
            }
            .accessibilityLabel("\(change.name), \(change.status.label), \(change.additions ?? 0) lines added, \(change.deletions ?? 0) removed")
            .accessibilityValue(isReviewed ? "Reviewed" : progress.map { "\($0.reviewed) of \($0.of) parts reviewed" } ?? "")
            .accessibilityAddTraits(isShown ? .isSelected : [])
            .accessibilityHint(isShown ? "Closes its changes" : "Shows its changes over the chat")
        }
        .frame(height: Self.height)
        .contentShape(Rectangle())
        .onHover(perform: onHover)
        .help(change.oldPath.map { "\(change.path)\nfrom \($0)" } ?? change.path)
    }
}
#endif
