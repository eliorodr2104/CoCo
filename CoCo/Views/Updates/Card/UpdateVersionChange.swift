#if os(macOS)
import SwiftUI

/// `0.0.2 → 0.0.3 (9.4 MB)`, with what changed of the number in the accent. As the card opens a light goes over that part:
/// where it has been, the words' own colour has turned into neon.
struct UpdateVersionChange: View {

    private static let duration = 1.1
    /// Over how much of the way the light fades out.
    private static let edge: CGFloat = 16

    let old : String
    let new : String
    let size: Int64?

    /// From 0 to 1, how far the light is.
    @State
    private var progress: CGFloat = 0

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let parts = UpdateWording.change(from: old, to: new)

        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(old)
                .foregroundStyle(SettingsInk.quiet)
            Image(systemName: "arrow.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(SettingsInk.quiet)
            HStack(spacing: 0) {
                Text(parts.same)
                neon(parts.changed)
            }
            if let size {
                Text("(\(UpdateWording.size(size)))")
                    .font(.system(size: 14, weight: .medium).monospacedDigit())
                    .foregroundStyle(SettingsInk.quiet)
            }
        }
        .font(.system(size: 25, weight: .bold, design: .rounded).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("From version \(old) to \(new)" + (size.map { ", \(UpdateWording.size($0))" } ?? ""))
        .onAppear {
            guard !reducesMotion else { return progress = 1 }

            // Once the popover is all there.
            withAnimation(.easeInOut(duration: Self.duration).delay(0.35)) { progress = 1 }
        }
    }

    private func neon(_ text: String) -> some View {
        let accent = UpdateInk.accent(in: colorScheme, on: theme)
        // White on a dark card, and on a light one no more than a brighter accent, or it would be gone.
        let spark  = colorScheme == .dark ? Color.white : accent.mix(with: .white, by: 0.5)

        return Text(text)
            .mask { sweep { light(over: $0, isLit: false) } }
            .overlay {
                // The glow reaches past the letters.
                Text(text)
                    .foregroundStyle(accent)
                    .shadow(color: accent.opacity(colorScheme == .dark ? 0.75 : 0.35), radius: 7)
                    .padding(Self.edge)
                    .mask { sweep { light(over: $0 - 2 * Self.edge, isLit: true).offset(x: Self.edge) } }
                    .padding(-Self.edge)
            }
            .overlay {
                Text(text)
                    .foregroundStyle(spark)
                    .shadow(color: accent, radius: 5)
                    .padding(Self.edge)
                    .mask { sweep { band(over: $0 - 2 * Self.edge).offset(x: Self.edge) } }
                    .padding(-Self.edge)
                    .accessibilityHidden(true)
            }
    }

    private func sweep(@ViewBuilder _ content: @escaping (_ width: CGFloat) -> some View) -> some View {
        GeometryReader { content($0.size.width) }
    }

    /// Where the light starts to fade: before the letters and their glow at first, and past both at the end.
    private func front(over width: CGFloat) -> CGFloat {
        -2 * Self.edge + (width + 3 * Self.edge) * progress
    }

    /// What the light has been over, or what it has not. Both meet where it is.
    private func light(over width: CGFloat, isLit: Bool) -> some View {
        let side = width + 4 * Self.edge
        return HStack(spacing: 0) {
            Color.black.opacity(isLit ? 1 : 0).frame(width: side)
            LinearGradient(colors: isLit ? [.black, .clear] : [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.edge)
            Color.black.opacity(isLit ? 0 : 1).frame(width: side)
        }
        .offset(x: front(over: width) - side)
    }

    private func band(over width: CGFloat) -> some View {
        LinearGradient(colors: [.clear, .black, .clear], startPoint: .leading, endPoint: .trailing)
            .frame(width: 2 * Self.edge)
            .offset(x: front(over: width) - Self.edge / 2)
    }
}
#endif
