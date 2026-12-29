#if os(macOS)
import SwiftUI

/// `Details` with no tab open: what they are for, and a card for each thing that can be opened in them.
struct InspectorEmptyState: View {

    /// Three cards fit beside each other, and four are two over two.
    private static let width: CGFloat = 304

    static let title = "Details"
    static let intro = "Add views and tools beside this chat."

    let hasFolder     : Bool
    /// Taken for one until it is known not to be.
    let isRepository  : Bool
    let onOpen        : (GitSection) -> Void
    /// Nil offers none.
    let onNewTerminal : (() -> Void)?
    /// Links the project to its folder; nil when there is no project.
    let onChooseFolder: (() -> Void)?

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 5) {
                Text(Self.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
                Text(Self.intro)
                    .font(.system(size: 13))
                    .foregroundStyle(Color(ComposerBox.quietLabel))
            }

            BalancedCardGrid(
                items         : InspectorCard.all(offersTerminal: onNewTerminal != nil),
                minColumnWidth: 88,
                spacing       : 8
            ) { card in
                InspectorCardButton(card: card) { open(card) }
                    .disabled(!card.isAvailable(hasFolder: hasFolder, isRepository: isRepository))
            }

            if let note = Self.note(hasFolder: hasFolder, isRepository: isRepository) {
                VStack(spacing: 10) {
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(ComposerBox.quietLabel))
                    if !hasFolder, let onChooseFolder {
                        Button("Choose Folder…", action: onChooseFolder)
                            .controlSize(.regular)
                    }
                }
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: Self.width)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    private func open(_ card: InspectorCard) {
        switch card {
        case .section(let section): onOpen(section)
        case .terminal:             onNewTerminal?()
        }
    }

    /// What the cards that can not be pressed wait for. A repository that can not be read says why in its own tab.
    static func note(hasFolder: Bool, isRepository: Bool) -> String? {
        if !hasFolder { return "These need a project folder." }
        return isRepository ? nil : "Changes, commits and worktrees need a Git repository."
    }
}
#endif
