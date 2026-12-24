#if os(macOS)
import SwiftUI

/// A changed file on the tree. A press shows its lines under the tree; its counts, or a double press, open them over
/// the composer.
struct ChangeFileRow: View {

    static let height: CGFloat = 30

    let change      : GitFileChange
    /// For a file that no folder's name is over.
    let showsFolder : Bool
    let isChosen    : Bool
    let isReviewed  : Bool
    /// How many of its hunks are, when some are and some are not.
    let progress    : (reviewed: Int, of: Int)?
    let isLast      : Bool
    let onChoose    : () -> Void
    let onShow      : (_ words: @escaping () -> QuoteOrigin?) -> Void

    @State
    private var isHovered = false

    @State
    private var anchor = NSView()

    var body: some View {
        HStack(spacing: 0) {
            TreeRail(reach: isChosen ? .chosen : isHovered ? .hovered : .none, isLast: isLast)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(change.name)
                    .font(.system(size: 13, weight: isChosen ? .semibold : .regular))
                    .foregroundStyle(isReviewed && !isChosen ? .secondary : .primary)
                    .truncationMode(.middle)
                    .layoutPriority(1)
                    .background { WindowAnchor(view: anchor) }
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
                        .help("Reviewed")
                } else if let progress, progress.reviewed > 0 {
                    Text("\(progress.reviewed)/\(progress.of)")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .help("\(progress.reviewed) of \(progress.of) parts reviewed")
                }
                Spacer(minLength: 8)
            }
            .lineLimit(1)

            DiffLink(action: show) {
                FileFacts(change: change)
                    .frame(height: Self.height)
            }
            .help("Show the changes over the chat")
            .accessibilityHidden(true)
        }
        .frame(height: Self.height)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .gesture(TapGesture(count: 2).onEnded { show { [anchor] in QuoteOrigin(words: anchor) } })
        .simultaneousGesture(TapGesture().onEnded(onChoose))
        .help(change.oldPath.map { "\(change.path)\nfrom \($0)" } ?? change.path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(change.name), \(change.status.label), \(change.additions ?? 0) lines added, \(change.deletions ?? 0) removed")
        .accessibilityValue(isReviewed ? "Reviewed" : progress.map { "\($0.reviewed) of \($0.of) parts reviewed" } ?? "")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onChoose)
        .accessibilityAction(named: "Show over the chat") { show { [anchor] in QuoteOrigin(words: anchor) } }
    }

    private func show(from words: @escaping () -> QuoteOrigin?) {
        onChoose()
        onShow(words)
    }
}
#endif
