#if os(macOS)
import SwiftUI

/// The panes by group, or while something is looked for, those that have it with what was found in each.
struct SettingsSidebar: View {

    private enum Row: Hashable {
        case tab(SettingsTab)
        case item(SettingsItem)
    }

    @Bindable
    var navigation: SettingsNavigation

    @FocusState
    private var isSearching: Bool

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        let search = navigation.search

        List(selection: selection) {
            ForEach(SettingsGroup.allCases) { group in
                let matches = search.matches.filter { $0.tab.group == group }
                if !matches.isEmpty {
                    Section {
                        ForEach(matches) { match in
                            Label {
                                // Said here: the list keeps the first chosen row bold when another is chosen for it.
                                Text(match.tab.title)
                                    .fontWeight(match.tab == navigation.tab ? .semibold : .regular)
                            } icon: {
                                SettingsSidebarIcon(symbolName: match.tab.symbolName)
                            }
                            .tag(Row.tab(match.tab))
                            ForEach(match.items) { item in
                                Text(item.title)
                                    .font(.callout)
                                    .lineLimit(1)
                                    .padding(.leading, 26)
                                    .tag(Row.item(item))
                                    .accessibilityHint("Shows it in \(item.tab.title)")
                            }
                        }
                    } header: {
                        Text(group.title)
                            .foregroundStyle(SettingsInk.quiet)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        // AppKit keeps the chosen row in the accent it was drawn with: another theme takes a new list.
        .id(theme)
        .overlay {
            if search.matches.isEmpty {
                ContentUnavailableView.search(text: navigation.query)
            }
        }
        .searchable(text: $navigation.query, placement: .sidebar, prompt: "Search settings")
        .searchFocused($isSearching)
        .onSubmit(of: .search, navigation.openFirst)
        .background {
            Button("Search Settings") { isSearching = true }
                .keyboardShortcut("f")
                .hidden()
                .accessibilityHidden(true)
        }
    }

    /// The found setting while it is listed, else the pane it is in.
    private var selection: Binding<Row?> {
        Binding(
            get: {
                if navigation.search.isActive, let arrival = navigation.arrival { return .item(arrival.item) }
                return .tab(navigation.tab)
            },
            set: { row in
                switch row {
                case .tab(let tab):   navigation.select(tab)
                case .item(let item): navigation.open(item)
                case nil:             break
                }
            }
        )
    }
}
#endif
