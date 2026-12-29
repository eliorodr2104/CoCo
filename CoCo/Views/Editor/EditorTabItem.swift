#if os(macOS)
import AppKit
import SwiftUI

/// The tab of an open file: its icon, its name, and how it stands to the disk, where the pointer finds what closes it.
struct EditorTabItem: View {

    static let height: CGFloat = 28
    /// What a tab that is not chosen has under it, and has where the pointer is.
    static let quietFill = 0.03
    static let hoverFill = 0.07

    private static let font   = NSFont.systemFont(ofSize: 12.5, weight: .medium)
    private static let italic = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(.italic), size: 12.5) ?? font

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
    /// The next file that is glanced at takes its place.
    var isTransient = false
    /// The capsule under the chosen one, which goes from tab to tab.
    let capsule : Namespace.ID
    let onChoose: () -> Void
    let onClose : () -> Void
    let onReveal: () -> Void
    let onCopy  : () -> Void
    /// Has a transient one stay.
    var onKeep  : () -> Void = {}

    @State
    private var isHovered = false

    /// The pointer is on the × itself.
    @State
    var isCloseHovered = false

    @FocusState
    private var isCloseFocused: Bool

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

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
                    // Another file in the same tab: its name sweeps over this one, and at once with Reduce Motion.
                    MetalBlurText(
                        name,
                        font     : isTransient ? Self.italic : Self.font,
                        textColor: isChosen ? .primary : SidebarInk.quiet,
                        duration : 0.45
                    )
                    // The room it keeps for its letters, which the icon is not to be pushed by.
                    .padding(.trailing, -6)
                    // Clicks are for the tab.
                    .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded(onKeep))
            .help(([path] + [AgentDot.words(for: light)].compactMap(\.self)).joined(separator: "\n"))
            .accessibilityLabel(name)
            .accessibilityValue([isTransient ? "Temporary" : nil, mark?.words, AgentDot.words(for: light)].compactMap(\.self).joined(separator: ", "))
            .accessibilityAddTraits(isChosen ? .isSelected : [])

            ZStack {
                if let mark, !offersClose { sign(mark) }
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        // Clear, not gone: the keyboard and VoiceOver always find it.
                        .foregroundStyle(isCloseHovered ? Color.primary : SidebarInk.quiet.opacity(offersClose ? 1 : 0))
                        .frame(width: 16, height: 16)
                        .background {
                            Circle()
                                .fill(Color.primary.opacity(0.14))
                                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                                .opacity(isCloseHovered ? 1 : 0)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isCloseHovered = $0 }
                .animation(reducesMotion ? nil : .easeOut(duration: 0.14), value: isCloseHovered)
                .focused($isCloseFocused)
                .help("Close \(name)")
                .accessibilityLabel("Close \(name)")
            }
            .frame(width: 16, height: 16)
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
        .frame(height: Self.height)
        .background {
            if isChosen {
                // Clear glass on the band is as grey as the tabs beside it in the light appearance.
                Color.clear
                    .liquidGlassSurface(in: Capsule(), tint: SettingsInk.thumb(in: colorScheme))
                    .matchedGeometryEffect(id: "chosen", in: capsule)
            } else {
                Capsule()
                    .fill(Color.primary.opacity(isHovered ? Self.hoverFill : Self.quietFill))
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
            }
        }
        // The capsule goes under the names on its way.
        .zIndex(isChosen ? -1 : 0)
        .onHover { isHovered = $0 }
        .contextMenu {
            if isTransient { Button("Keep Tab Open", action: onKeep) }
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
