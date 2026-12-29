import SwiftUI

/// Small tinted capsule for status, bridge, and scope labels.
struct StatusPill: View {

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    private static let tint = 0.14

    let title: String
    var color: Color = .secondary

    var body: some View {
        Text(title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(color.legible(in: colorScheme, on: theme, tint: Self.tint))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(Self.tint), in: Capsule())
    }
}

#Preview("Status Pill · Dark") {
    HStack {
        StatusPill(title: "Ready", color: .green)
        StatusPill(title: "Needs login", color: .orange)
        StatusPill(title: "ACP")
    }
    .padding()
    .preferredColorScheme(.dark)
}
