#if os(macOS)
import SwiftUI

/// Gives a terminal only the sizes its place comes to rest at, not every one on the way: it wraps its whole scrollback
/// anew for each width. Until then it stays as it is, cut where the room ends.
struct SettledRoom<Content: View>: View {

    /// How long the room has to stay as it is before the terminal takes it.
    static var calm: Duration { .milliseconds(120) }

    /// Narrower than this the place is closed, or still opening, and nothing is shown in it.
    var minimumWidth: CGFloat = 1

    @ViewBuilder
    let content: Content

    @State
    private var room = CGSize.zero

    /// The size the content has.
    @State
    private var fitted: CGSize?

    var body: some View {
        Color.clear
            .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
            .overlay(alignment: .topLeading) {
                if let fitted {
                    content.frame(width: fitted.width, height: fitted.height)
                }
            }
            .clipped()
            .task(id: room) {
                guard room.width >= minimumWidth, room.height >= 1 else { return }

                if fitted != nil {
                    try? await Task.sleep(for: Self.calm)
                    guard !Task.isCancelled else { return }
                }
                fitted = room
            }
    }
}
#endif
