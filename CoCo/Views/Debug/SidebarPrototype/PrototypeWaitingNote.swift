#if DEBUG && os(macOS)
import SwiftUI

/// Says that chats the filter leaves out wait for the person, and shows them.
struct PrototypeWaitingNote: View {

    let count : Int
    let action: () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                PrototypeNode(reach: .waiting, color: Color.orange.legible(in: colorScheme, on: theme, tint: 0.14))
                Text(count == 1 ? "1 hidden chat needs you" : "\(count) hidden chats need you")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.orange.legible(in: colorScheme, on: theme, tint: 0.14))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("Show")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Color.orange.opacity(0.14), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
#endif
