#if os(macOS)
import SwiftUI

/// Words of a request's card that can be taken into the message being written: what is asked, the command to
/// approve, a choice.
struct InteractionPart: Equatable {

    /// The space of the whole card.
    nonisolated static let space = "coco.interaction"

    let id    : String
    let text  : String
    let kind  : MessageQuote.Kind
    let radius: CGFloat
    /// In the card's space.
    var frame : CGRect = .zero
}

extension View {

    /// Lets the view be taken as `part`: where it is goes to `onPlace`, and its menu can do it too.
    func interactionPart(
        _ part : InteractionPart,
        onPlace: @escaping (InteractionPart) -> Void,
        onAdd  : @escaping (InteractionPart) -> Void
    ) -> some View {
        onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(InteractionPart.space))
        } action: { frame in
            var placed   = part
            placed.frame = frame
            onPlace(placed)
        }
        .contextMenu {
            Group {
                Button("Add to Message", systemImage: "text.append") { onAdd(part) }
                Button("Copy", systemImage: "document.on.document") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(part.text, forType: .string)
                }
            }
            .menuIcons()
        }
        .accessibilityAction(named: "Add to your message") { onAdd(part) }
    }
}
#endif
