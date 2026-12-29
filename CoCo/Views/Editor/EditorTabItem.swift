#if os(macOS)
import AppKit
import SwiftUI

/// The tab of an open file: its icon, its name, and how it stands to the disk, where the pointer finds what pins and what
/// closes it.
struct EditorTabItem: View {

    static let height: CGFloat = 28
    /// What a tab that is not chosen has under it, and has where the pointer is.
    static let quietFill = 0.03
    static let hoverFill = 0.07
    /// Between the name and what there is to press.
    private static let gap: CGFloat = 4
    /// Between the icon and the name.
    private static let iconGap: CGFloat = 6

    private static let font = NSFont.systemFont(ofSize: 12.5, weight: .medium)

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
    /// No other file takes its place.
    var isPinned = false
    /// The capsule under the chosen one, which goes from tab to tab.
    let capsule : Namespace.ID
    let onChoose: () -> Void
    let onClose : () -> Void
    let onReveal: () -> Void
    let onCopy  : () -> Void
    /// Pins it, or no longer.
    var onPin   : () -> Void = {}

    @State
    private var isHovered = false

    /// The pointer is on the × itself.
    @State
    var isCloseHovered = false

    @State
    private var isPinHovered = false

    @FocusState
    private var isCloseFocused: Bool

    @FocusState
    private var isPinFocused: Bool

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var offersClose: Bool { isHovered || isCloseFocused || (isChosen && mark == nil) }

    /// A pinned tab always shows its pin.
    private var offersPin: Bool { isPinned || isChosen || isHovered || isPinFocused }

    private var pinInk: Color {
        if isPinHovered || (isPinned && isChosen) { return .primary }

        return SidebarInk.quiet.opacity(offersPin ? 1 : 0)
    }

    var body: some View {
        HStack(spacing: Self.gap) {
            Button(action: onChoose) {
                // What there is for the name is known before it is drawn: one that is too long for it has its ellipsis
                // from the start, and not only once the tab has settled.
                GeometryReader { room in
                    title(in: room.size.width)
                        .frame(width: room.size.width, height: room.size.height)
                }
                // The name before is drawn whole on its way out, from where a shorter one begins, which is further in: what
                // goes on past the pin is cut there.
                .padding(.trailing, Self.gap)
                .clipped()
                .padding(.trailing, -Self.gap)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(([path] + [AgentDot.words(for: light)].compactMap(\.self)).joined(separator: "\n"))
            .accessibilityLabel(name)
            .accessibilityValue([isPinned ? "Pinned" : nil, mark?.words, AgentDot.words(for: light)].compactMap(\.self).joined(separator: ", "))
            .accessibilityAddTraits(isChosen ? .isSelected : [])

            // The pin keeps its place where it is not seen, so the name is not cut anew as it comes and goes.
            HStack(spacing: 0) {
                control(isLit: isPinHovered, action: onPin) {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(pinInk)
                        .contentTransition(reducesMotion ? .opacity : .symbolEffect(.replace))
                        .animation(reducesMotion ? nil : .default, value: isPinned)
                }
                .onHover { isPinHovered = $0 }
                .focused($isPinFocused)
                .help(isPinned ? "Unpin Tab" : "Pin Tab")
                .accessibilityLabel(isPinned ? "Unpin Tab" : "Pin Tab")

                ZStack {
                    if let mark, !offersClose { sign(mark) }
                    control(isLit: isCloseHovered, action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            // Clear, not gone: the keyboard and VoiceOver always find it.
                            .foregroundStyle(isCloseHovered ? Color.primary : SidebarInk.quiet.opacity(offersClose ? 1 : 0))
                    }
                    .onHover { isCloseHovered = $0 }
                    .focused($isCloseFocused)
                    .help("Close \(name)")
                    .accessibilityLabel("Close \(name)")
                }
                .frame(width: 16, height: 16)
            }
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
            Group {
                Button(isPinned ? "Unpin Tab" : "Pin Tab", systemImage: isPinned ? "pin.slash" : "pin", action: onPin)
                Button("Close Tab", systemImage: "xmark", action: onClose)
                Divider()
                Button("Reveal in Finder", systemImage: "folder", action: onReveal)
                Button("Copy Relative Path", systemImage: "document.on.document", action: onCopy)
            }
            .menuIcons()
        }
        .accessibilityElement(children: .contain)
    }

    /// What there is to press at the end of the tab, with a round light behind it under the pointer.
    private func control(isLit: Bool, action: @escaping () -> Void, @ViewBuilder symbol: () -> some View) -> some View {
        Button(action: action) {
            symbol()
                .frame(width: 16, height: 16)
                .background {
                    Circle()
                        .fill(Color.primary.opacity(0.14))
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                        .opacity(isLit ? 1 : 0)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.14), value: isLit)
    }

    /// The icon and the name, in the middle of `width`.
    private func title(in width: CGFloat) -> some View {
        let icon = FileExtensionIcon.image(forExtension: (name as NSString).pathExtension, pointSize: 13)
        let left = width - (icon.map { $0.size.width + Self.iconGap } ?? 0)

        return HStack(spacing: Self.iconGap) {
            if let icon {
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
                font     : Self.font,
                textColor: isChosen ? .primary : SidebarInk.quiet,
                duration : 0.45,
                maxWidth : max(left + Self.gap, 0)
            )
            // The room it keeps for its letters, which the icon is not to be pushed by. No more of it than there
            // is before the pin, or a name that is cut to fit would end under that.
            .padding(.trailing, -Self.gap)
            // Clicks are for the tab.
            .allowsHitTesting(false)
        }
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
