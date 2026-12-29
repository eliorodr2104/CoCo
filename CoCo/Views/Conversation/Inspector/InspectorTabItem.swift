#if os(macOS)
import SwiftUI

/// A tab of `Details`: a part of the project, a docked terminal with how its shell stands, a file, or the chat. Each has
/// what closes it, if it can be.
struct InspectorTabItem: View {

    private static let nameWidth: CGFloat = 120
    private static let gap      : CGFloat = 2
    private static let cross    : CGFloat = 16

    /// What the × takes behind the name.
    static let closeWidth = gap + cross

    let name    : String
    let help    : String
    /// Of a terminal; nil for anything else.
    var state   : TerminalSessionState?
    /// Of a file, for its icon.
    var fileExtension: String?
    /// The folder a terminal was started in, when its chat is in another one now.
    var origin  : URL?
    let isChosen: Bool
    let onChoose: () -> Void
    /// Nil when it can not be closed from here.
    let onClose : (() -> Void)?

    @State
    private var isHovered = false

    @FocusState
    private var isCloseFocused: Bool

    private var spoken: String {
        guard let state else { return name }

        let words = "\(name), terminal, \(TerminalStatusMark.words(for: state))"
        return origin.map { "\(words), in \($0.lastPathComponent)" } ?? words
    }

    var body: some View {
        HStack(spacing: Self.gap) {
            Button(action: onChoose) {
                HStack(spacing: 5) {
                    if let state { TerminalStatusMark(state: state) }
                    if let fileExtension, let icon = FileExtensionIcon.image(forExtension: fileExtension, pointSize: 13) {
                        Image(nsImage: icon)
                            .accessibilityHidden(true)
                    }
                    Text(name)
                        .fontWeight(.medium)
                        .foregroundStyle(InspectorInk(isStrong: isChosen))
                        .frame(maxWidth: Self.nameWidth, alignment: .leading)
                    if let origin {
                        Text(origin.lastPathComponent)
                            .font(.system(size: 11))
                            .foregroundStyle(InspectorInk(isStrong: false))
                            .frame(maxWidth: Self.nameWidth, alignment: .leading)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(origin.map { "\(help)\nStarted in \(($0.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath)" } ?? help)
            .accessibilityLabel(spoken)
            .accessibilityAddTraits(isChosen ? .isSelected : [])

            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        // Clear, not gone: its place is kept, and the keyboard and VoiceOver always find it.
                        .foregroundStyle(isChosen || isHovered || isCloseFocused ? AnyShapeStyle(InspectorInk(isStrong: false)) : AnyShapeStyle(.clear))
                        .frame(width: Self.cross, height: Self.cross)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($isCloseFocused)
                .help("Close \(name)")
                .accessibilityLabel("Close \(name)")
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .onHover { isHovered = $0 }
        .contextMenu {
            if let onClose {
                Button(state == nil ? "Close Tab" : "Close Terminal", systemImage: "xmark", action: onClose)
                    .menuIcons()
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// What a terminal goes by, also when its shell gave it no name.
    static func name(of title: String) -> String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? "Terminal" : title
    }
}
#endif
