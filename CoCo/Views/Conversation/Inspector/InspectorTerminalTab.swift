#if os(macOS)
import SwiftUI

/// A docked terminal among the tabs of `Details`: how its shell stands, its name, and what closes it.
struct InspectorTerminalTab: View {

    private static let nameWidth: CGFloat = 120

    let session : any TerminalSessionProtocol
    let isChosen: Bool
    let onChoose: () -> Void
    /// Nil when it can not be closed from here.
    let onClose : (() -> Void)?

    @State
    private var isHovered = false

    @FocusState
    private var isCloseFocused: Bool

    var body: some View {
        let name = Self.name(of: session.title)

        HStack(spacing: 2) {
            Button(action: onChoose) {
                HStack(spacing: 5) {
                    TerminalStatusMark(state: session.state)
                    Text(name)
                        .fontWeight(.medium)
                        .foregroundStyle(isChosen ? .primary : .secondary)
                        .frame(maxWidth: Self.nameWidth, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(name)
            .accessibilityLabel("\(name), terminal, \(TerminalStatusMark.words(for: session.state))")
            .accessibilityAddTraits(isChosen ? .isSelected : [])

            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        // Clear, not gone: its place is kept, and the keyboard and VoiceOver always find it.
                        .foregroundStyle(isChosen || isHovered || isCloseFocused ? AnyShapeStyle(.secondary) : AnyShapeStyle(.clear))
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($isCloseFocused)
                .help("Close this terminal")
                .accessibilityLabel("Close \(name)")
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .onHover { isHovered = $0 }
        .contextMenu {
            if let onClose { Button("Close Terminal", action: onClose) }
        }
        .accessibilityElement(children: .contain)
    }

    static func name(of title: String) -> String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? "Terminal" : title
    }
}
#endif
