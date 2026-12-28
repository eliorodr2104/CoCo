#if os(macOS)
import SwiftUI

/// The tab of an open file: its icon, its name, and how it stands to the disk, where the pointer finds what closes it.
struct EditorTabItem: View {

    static let height: CGFloat = 28
    private static let nameWidth: CGFloat = 200
    private static let shape = CoCoRadii.shape(CoCoRadii.control - 1)

    /// What there is to say of the file, in the place of the ×.
    enum Mark: Hashable {
        /// Something is not saved yet.
        case edited
        /// Nothing is saved until the person chooses between some lines.
        case divided
        /// Nor until something else is done.
        case stopped
        /// It can only be read.
        case locked

        var words: String {
            switch self {
            case .edited : "Not saved yet"
            case .divided: "Lines to choose between"
            case .stopped: "Needs your attention"
            case .locked : "Read-only"
            }
        }
    }

    let name    : String
    /// From the project's folder.
    let path    : String
    let mark    : Mark?
    /// Of the agent that is at the file.
    var light   : HunkGlow.Light?
    let isChosen: Bool
    /// The capsule under the chosen one, which goes from tab to tab.
    let capsule : Namespace.ID
    let onChoose: () -> Void
    let onClose : () -> Void
    let onReveal: () -> Void
    let onCopy  : () -> Void

    @State
    private var isHovered = false

    @FocusState
    private var isCloseFocused: Bool

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.cocoTheme)
    private var theme

    private var offersClose: Bool { isHovered || isCloseFocused || (isChosen && mark == nil) }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onChoose) {
                HStack(spacing: 6) {
                    if let icon = FileExtensionIcon.image(forExtension: (name as NSString).pathExtension, pointSize: 13) {
                        Image(nsImage: icon)
                            .accessibilityHidden(true)
                            .overlay(alignment: .bottomTrailing) {
                                AgentDot(light: light)
                                    .offset(x: 3, y: 2.5)
                            }
                    }
                    Text(name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(isChosen ? .primary : .secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: Self.nameWidth, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(([path] + [AgentDot.words(for: light)].compactMap(\.self)).joined(separator: "\n"))
            .accessibilityLabel(name)
            .accessibilityValue([mark?.words, AgentDot.words(for: light)].compactMap(\.self).joined(separator: ", "))
            .accessibilityAddTraits(isChosen ? .isSelected : [])

            ZStack {
                if let mark, !offersClose { sign(mark) }
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        // Clear, not gone: the keyboard and VoiceOver always find it.
                        .foregroundStyle(offersClose ? AnyShapeStyle(.secondary) : AnyShapeStyle(.clear))
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($isCloseFocused)
                .help("Close \(name)")
                .accessibilityLabel("Close \(name)")
            }
            .frame(width: 16, height: 16)
        }
        .padding(.leading, 9)
        .padding(.trailing, 6)
        .frame(height: Self.height)
        .background {
            if isChosen {
                Self.shape
                    .fill(Color.primary.opacity(appearsActive ? SidebarInk.selectedFill : 0.07))
                    .strokeBorder(Color.primary.opacity(0.08))
                    .matchedGeometryEffect(id: "chosen", in: capsule)
            } else if isHovered {
                Self.shape.fill(Color.primary.opacity(0.05))
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Close Tab", action: onClose)
            Divider()
            Button("Reveal in Finder", action: onReveal)
            Button("Copy Relative Path", action: onCopy)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func sign(_ mark: Mark) -> some View {
        switch mark {
        case .edited, .divided:
            Circle()
                .fill(mark == .edited ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color(theme.accentColorName)))
                .frame(width: 7, height: 7)
        case .stopped:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.orange)
        case .locked:
            Image(systemName: "lock.fill")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

extension EditorTabItem.Mark {

    init?(_ document: EditorDocument) {
        if document.problem != nil {
            self = .stopped
        } else if !document.conflicts.isEmpty {
            self = .divided
        } else if document.isUnsaved {
            self = .edited
        } else if document.phase == .open, !document.isWritable {
            self = .locked
        } else {
            return nil
        }
    }
}
#endif
