#if os(macOS)
import SwiftUI

/// SteerStrip displays pending steered messages waiting to join the active response next, keeping
/// the existing `ComposerTab` subcard layout with paging, edit, send-now, and remove actions.
struct SteerStrip: View {

    let items    : [String]
    let page     : Int
    let onPage   : (Int) -> Void
    let onSendNow: () -> Void
    let onDrop   : () -> Void
    var onEdit   : (() -> Void)?

    var body: some View {
        ComposerTabSlide(value: items.isEmpty ? nil : items) { shown in
            let safeIndex = shown.indices.contains(page) ? page : max(0, shown.count - 1)
            let shownText = shown.indices.contains(safeIndex) ? shown[safeIndex] : ""

            HStack(spacing: 10) {
                VStack(
                    alignment: .leading,
                    spacing  : 2
                ) {
                    Text(Self.heading(count: shown.count))
                        .font(.system(size: 12, weight: .medium))

                    Text(shownText)
                        .font(QueueStrip.font)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .stripAction(
                            onEdit,
                            help: "Edit this steered message."
                        )
                }
                .frame(
                    maxWidth : .infinity,
                    alignment: .leading
                )

                if shown.count > 1 {
                    pager(
                        count: shown.count,
                        index: safeIndex
                    )
                }

                Button(
                    "Send Now",
                    action: onSendNow
                )
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .help("Interrupt the turn and send this steered message now.")

                Button(
                    "Remove Steered Message",
                    systemImage: "xmark",
                    action     : onDrop
                )
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Remove this steered message.")
            }
            .modifier(ComposerTab())
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Steering: \(shownText)")
        }
    }

    private func pager(
        count: Int,
        index: Int
    ) -> some View {
        HStack(spacing: 2) {
            Button(
                "Previous Steered Message",
                systemImage: "chevron.left"
            ) {
                onPage((index + count - 1) % count)
            }

            Text("\(index + 1)/\(count)")
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(.secondary)

            Button(
                "Next Steered Message",
                systemImage: "chevron.right"
            ) {
                onPage((index + 1) % count)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .controlSize(.small)
    }

    private static func heading(count: Int) -> String {
        count > 1
            ? "Steering · \(count) messages join the response next"
            : "Steering · joins the response next"
    }
}
#endif
