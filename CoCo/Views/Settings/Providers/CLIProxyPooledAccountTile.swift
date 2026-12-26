#if os(macOS)
import SwiftUI

/// Compact account quota tile inside a T3 Code–style pooled window strip.
/// Shows remaining fill proportionally on the left, subtle diagonal hatching on the used portion,
/// a colored initials badge, remaining percentage, and compact reset countdown when reported.
struct CLIProxyPooledAccountTile: View {

    let slot   : CLIProxyPooledLimits.AccountSlot
    var compact: Bool = false
    var now    : Date = .now

    private static let palette: [Color] = [
        Color(red: 0.85, green: 0.50, blue: 0.62), // rose
        Color(red: 0.45, green: 0.72, blue: 0.62), // sage
        Color(red: 0.54, green: 0.60, blue: 0.86), // indigo
        Color(red: 0.88, green: 0.63, blue: 0.46), // peach
        Color(red: 0.42, green: 0.70, blue: 0.82), // sky
        Color(red: 0.74, green: 0.56, blue: 0.82), // plum
    ]

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let remaining = min(max(slot.remainingFraction, 0), 1)
        let avatarColor = Self.palette[abs(slot.colorIndex) % Self.palette.count]
        let percentText = remaining.formatted(.percent.precision(.fractionLength(0)))
        let countdownText = slot.resetsAt.flatMap { $0 > now ? CLIProxyPooledLimits.compactCountdown(until: $0, from: now) : nil }
        let cornerRadius: CGFloat = compact ? 6 : 7
        let height: CGFloat = compact ? 26 : 30
        let fillColor = colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.09)
        let baseColor = colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.03)
        let hatchColor = colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
        let edgeColor = slot.health.category == .healthy
            ? (colorScheme == .dark ? Color.white.opacity(0.65) : Color.black.opacity(0.42))
            : Color.orange

        HStack(spacing: compact ? 5 : 6) {
            Text(slot.initials)
                .font(.system(size: compact ? 8.5 : 9.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: compact ? 16 : 18, height: compact ? 16 : 18)
                .background(Circle().fill(avatarColor))

            Text(percentText)
                .font(.system(size: compact ? 10.5 : 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)

            if let countdownText {
                HStack(spacing: 2.5) {
                    Image(systemName: "arrow.trianglehead.2.clockwise")
                        .font(.system(size: compact ? 8 : 8.5, weight: .medium))
                    Text(countdownText)
                        .font(.system(size: compact ? 9.5 : 10.5))
                        .monospacedDigit()
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, compact ? 6 : 8)
        .frame(height: height)
        .background {
            GeometryReader { proxy in
                let width = proxy.size.width
                let splitX = max(0, min(width, width * remaining))
                ZStack(alignment: .leading) {
                    Rectangle().fill(baseColor)
                    if remaining < 0.999 {
                        diagonalHatch(in: proxy.size, startingAt: splitX)
                            .stroke(hatchColor, lineWidth: 1)
                    }
                    Rectangle()
                        .fill(fillColor)
                        .frame(width: splitX)
                    if remaining > 0.001, remaining < 0.999 {
                        Rectangle()
                            .fill(edgeColor)
                            .frame(width: 1.5)
                            .offset(x: max(0, splitX - 0.75))
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(slot.isStaleReading ? 0.25 : 0.14), lineWidth: 0.75)
        }
        .opacity(slot.isStaleReading ? 0.75 : 1)
        .help(tooltipText(percentText: percentText))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(percentText: percentText, countdownText: countdownText))
    }

    private func diagonalHatch(in size: CGSize, startingAt startX: CGFloat) -> Path {
        Path { path in
            let step: CGFloat = 6
            let height = size.height
            var x = startX - height
            while x < size.width + height {
                let p0 = CGPoint(x: x, y: height)
                let p1 = CGPoint(x: x + height, y: 0)
                if max(p0.x, p1.x) >= startX {
                    path.move(to: p0)
                    path.addLine(to: p1)
                }
                x += step
            }
        }
    }

    private func tooltipText(percentText: String) -> String {
        var lines: [String] = [slot.displayName]
        if let email = slot.email, email != slot.displayName {
            lines.append(email)
        }
        if let plan = slot.plan {
            lines.append("Plan: \(plan)")
        }
        lines.append("Remaining: \(percentText) · \(slot.health.title)")
        if let resetsAt = slot.resetsAt {
            lines.append("Resets: \(resetsAt.formatted(date: .abbreviated, time: .shortened))")
        }
        if slot.isStaleReading {
            lines.append("Stale reading")
        }
        return lines.joined(separator: "\n")
    }

    private func accessibilityText(percentText: String, countdownText: String?) -> String {
        var text = "\(slot.displayName), \(percentText) left"
        if let countdownText {
            text += ", resets in \(countdownText)"
        }
        if slot.health.category != .healthy {
            text += ", \(slot.health.title)"
        }
        return text
    }
}
#endif
