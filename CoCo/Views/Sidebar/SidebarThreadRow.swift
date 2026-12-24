import SwiftUI

/// A thread under its project: the state in the rail below the project's folder, the title on the
/// whole width, and under it what the thread is doing and when it last moved.
struct SidebarThreadRow: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.control)

    let thread    : SidebarThread
    let isSelected: Bool
    /// Answers that arrived while another chat was on screen.
    var replies   : Int = 0
    /// Asks to delete the thread; nil offers no such thing.
    var onDelete  : (() -> Void)? = nil
    let action    : () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.appearsActive)
    private var appearsActive

    @State
    private var isHovered: Bool = false

    private var fillOpacity: Double {
        if isSelected {
            return appearsActive ? 0.10 : 0.07
        }
        return isHovered ? 0.05 : 0
    }

    var body: some View {
        Button(action: action) {
            HStack(
                alignment: .top,
                spacing  : SidebarMetrics.railGap
            ) {
                SidebarStatusMark(
                    status  : thread.status,
                    isUnread: thread.hasUnreadReply
                )

                VStack(
                    alignment: .leading,
                    spacing  : 2
                ) {
                    Text(thread.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .truncationMode(.tail)
                        .frame(height: SidebarMetrics.rail)

                    caption
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
            }
            .padding(.horizontal, SidebarMetrics.rowPadding)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(fillOpacity), in: Self.shape)
            .overlay {
                if isSelected {
                    Self.shape.strokeBorder(Color.primary.opacity(0.08))
                }
            }
            .modifier(ArrivalSheen(arrivals: replies))
            .contentShape(Self.shape)
            .contentShape(.focusEffect, Self.shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("\(thread.title)\n\(thread.stateTitle) · \(thread.lastMessageAt.formatted(date: .abbreviated, time: .shortened))")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(thread.title)
        .accessibilityValue("\(thread.stateTitle), \(Self.timestamp(thread.lastMessageAt))")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
        .accessibilityActions { deleteButton }
        .contextMenu { deleteButton }
    }

    @ViewBuilder
    private var deleteButton: some View {
        if let onDelete {
            Button("Delete…", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }

    private var caption: Text {
        let time = Self.timestamp(thread.lastMessageAt)
        guard let state = thread.status.caption else { return Text(time) }

        let color = thread.status.color(in: theme).legible(in: colorScheme, on: theme)
        return Text("\(Text(state).foregroundStyle(color)) · \(time)")
    }

    /// Shorter the further back: the time today, then the day, then the date.
    nonisolated static func timestamp(
        _ date  : Date,
        now     : Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to  : calendar.startOfDay(for: now)
        ).day ?? 0
        if days == 1 {
            return "Yesterday"
        }
        if (2..<7).contains(days) {
            return date.formatted(.dateTime.weekday(.wide))
        }
        return calendar.isDate(date, equalTo: now, toGranularity: .year)
            ? date.formatted(.dateTime.day().month(.abbreviated))
            : date.formatted(.dateTime.day().month(.abbreviated).year())
    }
}
