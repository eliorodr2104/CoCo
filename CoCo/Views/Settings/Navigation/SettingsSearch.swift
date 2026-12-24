import Foundation

/// What the sidebar shows for some words: each pane that has something of them, with what was found in it.
nonisolated struct SettingsSearch: Equatable, Sendable {

    struct Match: Equatable, Sendable, Identifiable {

        let tab  : SettingsTab
        /// Empty when nothing is looked for, or when only the pane's own name has the words.
        let items: [SettingsItem]

        var id: SettingsTab { tab }
    }

    let matches: [Match]
    let isActive: Bool

    init(_ query: String) {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        isActive = !words.isEmpty
        guard isActive else {
            matches = SettingsTab.allCases.map { Match(tab: $0, items: []) }
            return
        }
        matches = SettingsTab.allCases.compactMap { tab in
            let items = SettingsItem.all.filter { item in
                let own = "\(item.title) \(item.keywords)"
                // The name of the pane can help to say which, and is not enough by itself.
                return item.tab == tab && Self.has(words, in: "\(own) \(tab.title)") && words.contains { Self.has([$0], in: own) }
            }
            guard !items.isEmpty || Self.has(words, in: "\(tab.title) \(tab.subtitle)") else { return nil }

            return Match(tab: tab, items: items)
        }
    }

    private static func has(_ words: [String], in text: String) -> Bool {
        words.allSatisfy { text.localizedStandardContains($0) }
    }
}
