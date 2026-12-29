import SwiftUI

/// A project over its chats, or one of the groups that are of none. The whole line folds them, and closed it says what
/// goes on inside. A new chat in the project is offered while the pointer is on it.
struct SidebarProjectHeader: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.control)

    /// The slot of the new chat's button, before the chevron.
    private static let plusWidth: CGFloat = SidebarMetrics.rail + 4

    let group    : SidebarRow.Group
    /// Nil for the groups that are of none, which have no menu.
    var project  : SidebarProject?
    /// The way to one of its chats is lit, and starts here.
    let isLit    : Bool
    var isRenaming = false
    var onNewChat: (() -> Void)?
    /// What the menu offers, in groups.
    var actions  : [[SidebarProjectAction]] = []
    var onAction : (SidebarProjectAction) -> Void = { _ in }
    /// Called once the field is done, with nil when the name stays as it was.
    var onRename : (String?) -> Void = { _ in }
    let action   : () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @State
    private var isHovered = false

    private var offersNewChat: Bool { isHovered && onNewChat != nil }

    var body: some View {
        Group {
            #if os(macOS)
            if isRenaming {
                field
            } else {
                button
            }
            #else
            button
            #endif
        }
        .onHover { isHovered = $0 }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(isLit ? ink(Color(theme.accentColorName)) : SidebarInk.quiet)
            .animation(.easeOut(duration: 0.14), value: isLit)
            .frame(width: SidebarMetrics.rail)
            .frame(width: SidebarBranch.column, alignment: .leading)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(.tertiary)
            .rotationEffect(.degrees(group.isExpanded ? 90 : 0))
            .animation(reducesMotion ? nil : .easeInOut(duration: 0.2), value: group.isExpanded)
            .frame(width: SidebarMetrics.rail)
    }

    #if os(macOS)
    private var field: some View {
        HStack(spacing: 0) {
            icon.accessibilityHidden(true)
            SidebarProjectNameField(name: group.name, onEnd: onRename)
                .padding(.trailing, 8)
            chevron.accessibilityHidden(true)
        }
        .padding(.horizontal, SidebarMetrics.rowPadding)
        .frame(height: SidebarRow.headerHeight)
    }
    #endif

    private var button: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                icon

                Text(group.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SidebarInk.quiet)
                    .truncationMode(.middle)
                    #if os(macOS)
                    .background {
                        // Under the pointer is the only place for a press, and nothing lies over it there.
                        if isHovered, project != nil {
                            DeepPressReader { onAction(.rename) }
                        }
                    }
                    #endif
                    .layoutPriority(1)

                if group.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(SidebarInk.quiet)
                        .padding(.leading, 5)
                        .transition(.opacity)
                }

                Spacer(minLength: 8)

                if !group.isExpanded {
                    // In words when there is room for them, and in the tree's own signs when there is not: the name of
                    // the project comes first.
                    ViewThatFits(in: .horizontal) {
                        news(.words)
                        news(.counts)
                        news(.signs)
                    }
                    .font(.system(size: 11).monospacedDigit())
                    .padding(.trailing, offersNewChat ? Self.plusWidth : 4)
                    .transition(.opacity)
                }

                chevron
            }
            .lineLimit(1)
            .padding(.horizontal, SidebarMetrics.rowPadding)
            .frame(height: SidebarRow.headerHeight)
            .contentShape(Rectangle())
            .contentShape(.focusEffect, Self.shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(group.name)
        .accessibilityValue(spoken)
        .accessibilityAddTraits([.isButton, .isHeader])
        .accessibilityAction(.default, action)
        .accessibilityActions { menu }
        .overlay(alignment: .trailing) {
            if let onNewChat {
                Button("New Chat in \(group.name)", systemImage: "plus", action: onNewChat)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(SidebarInk.quiet)
                    .frame(width: Self.plusWidth, height: SidebarRow.headerHeight)
                    .contentShape(Rectangle())
                    .help("New chat in \(group.name)")
                    .opacity(isHovered ? 1 : 0)
                    .padding(.trailing, SidebarMetrics.rowPadding + SidebarMetrics.rail)
                    // The header itself offers it to VoiceOver.
                    .accessibilityHidden(true)
            }
        }
        .contextMenu { menu.menuIcons() }
    }

    /// An empty one does not open.
    @ViewBuilder
    private var menu: some View {
        if let project {
            ForEach(actions.indices, id: \.self) { index in
                if index > 0 {
                    Divider()
                }
                ForEach(actions[index], id: \.self) { item in
                    Button(item.title, systemImage: item.symbol, role: item.role) { onAction(item) }
                        .disabled(!item.isEnabled(for: project))
                }
            }
        }
    }

    private var symbol: String {
        switch group.kind {
            case .pinned  : "pin"
            case .project : group.isArchived ? "archivebox" : "folder"
            case .archived: "archivebox"
        }
    }

    // MARK: What goes on inside

    private enum Telling {

        case words
        case counts
        case signs
    }

    /// The states that say something, the most pressing first.
    private static let told: [(reach: SidebarReach, word: String)] = [
        (.waiting, "waiting"), (.failed, "failed"), (.working, "working"), (.unread, "unread"),
    ]

    private var news: [(reach: SidebarReach, word: String, count: Int)] {
        Self.told.compactMap { state in
            group.summary[state.reach].map { (state.reach, state.word, $0) }
        }
    }

    private var spoken: String {
        let place = group.isPinned ? ["Pinned"] : group.isArchived ? ["Archived"] : []
        guard !group.isExpanded else { return (place + ["Expanded"]).joined(separator: ", ") }

        let projects = group.projects == 0 ? [] : ["\(group.projects) \(group.projects == 1 ? "project" : "projects")"]
        return (place + ["Collapsed"] + projects + ["\(group.count - group.projects) chats"] + news.map { "\($0.count) \($0.word)" })
            .joined(separator: ", ")
    }

    private func news(_ telling: Telling) -> some View {
        HStack(spacing: telling == .words ? 4 : telling == .counts ? 6 : 0) {
            if news.isEmpty {
                Text("\(group.count)").foregroundStyle(SidebarInk.quiet)
            }
            ForEach(Array(news.enumerated()), id: \.element.reach) { index, state in
                let color = ink(state.reach.color(in: theme))
                if telling == .words {
                    if index > 0 {
                        Text("·").foregroundStyle(.tertiary)
                    }
                    Text("\(state.count) \(state.word)").foregroundStyle(color)
                } else {
                    HStack(spacing: 2) {
                        SidebarNode(reach: state.reach, color: color)
                        if telling == .counts {
                            Text("\(state.count)").foregroundStyle(color)
                        }
                    }
                }
            }
        }
        .fixedSize()
    }

    private func ink(_ color: Color) -> Color {
        SidebarInk.row(color, in: colorScheme, on: theme)
    }
}
