import SwiftUI

/// A chat under its project: its title on the whole width, and under it what the chat is doing and when it last moved.
/// Its node and branch are the tree's. The fill of an open row starts right after the node, and all of the line is a
/// button.
struct SidebarThreadRow: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.control)

    /// Between the edge of the fill and the words. As much as leaves the widest node clear of the fill.
    nonisolated static let inset: CGFloat = 5

    /// Where the fill starts: the words stay in the column of the headers'.
    nonisolated static let fillX: CGFloat = SidebarMetrics.rowPadding + SidebarBranch.column - inset

    let thread    : SidebarThread
    /// Its project, where the header over it does not say it.
    var project   : String? = nil
    let isSelected: Bool
    var isHovered : Bool = false
    var isDimmed  : Bool = false
    /// Answers that arrived while another chat was on screen.
    var replies   : Int = 0
    var onHover   : (Bool) -> Void = { _ in }
    /// What can be done with the thread; nil offers no such thing.
    var onPin     : (() -> Void)? = nil
    var onArchive : (() -> Void)? = nil
    var onDelete  : (() -> Void)? = nil
    let action    : () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.appearsActive)
    private var appearsActive

    private var fillOpacity: Double {
        if isSelected {
            return appearsActive ? SidebarInk.selectedFill : 0.07
        }
        return isHovered ? 0.05 : 0
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(thread.title)
                    .font(.system(size: 13, weight: isSelected || thread.hasUnreadReply ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .frame(height: SidebarMetrics.rail)

                caption
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(SidebarInk.subtitle)
            }
            .lineLimit(1)
            // Level with the node, a point under the edge of the fill.
            .padding(.top, 7)
            .padding(.leading, Self.inset)
            .padding(.trailing, SidebarMetrics.rowPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.primary.opacity(fillOpacity), in: Self.shape)
            .overlay {
                if isSelected {
                    Self.shape.strokeBorder(Color.primary.opacity(0.08))
                }
            }
            .modifier(ArrivalSheen(arrivals: replies))
            .contentShape(.focusEffect, Self.shape)
            .padding(.vertical, 1)
            .padding(.leading, Self.fillX)
            .frame(height: SidebarRow.chatHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isDimmed ? 0.26 : 1)
        .animation(.easeOut(duration: 0.16), value: isDimmed)
        .onHover(perform: onHover)
        .help("\(thread.title)\n\(thread.stateTitle) · \(thread.lastMessageAt.formatted(date: .abbreviated, time: .shortened))")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(thread.title)
        .accessibilityValue(([thread.stateTitle, project, Self.timestamp(thread.lastMessageAt)] as [String?]).compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
        .accessibilityActions { menu }
        .contextMenu { menu.menuIcons() }
    }

    @ViewBuilder
    private var menu: some View {
        if let onPin, !thread.isArchived {
            Button(thread.isPinned ? "Unpin" : "Pin", systemImage: thread.isPinned ? "pin.slash" : "pin", action: onPin)
        }
        if let onArchive {
            Button(
                thread.isArchived ? "Unarchive" : "Archive",
                systemImage: thread.isArchived ? "tray.and.arrow.up" : "archivebox",
                action     : onArchive
            )
            .disabled(!thread.isArchived && !thread.canBeArchived)
        }
        if let onDelete {
            Divider()
            Button("Delete…", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }

    private var caption: Text {
        let time = Self.timestamp(thread.lastMessageAt)
        let rest = project.map { "\(time) · \($0)" } ?? time
        guard let state = thread.status.caption else { return Text(rest) }

        let color = SidebarInk.row(thread.status.color(in: theme), in: colorScheme, on: theme)
        return Text("\(Text(state).foregroundStyle(color)) · \(rest)")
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
