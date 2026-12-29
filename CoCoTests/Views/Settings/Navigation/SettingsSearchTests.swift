import Testing
@testable import CoCo

@Suite("Settings search")
struct SettingsSearchTests {

    @Test("With nothing to look for, every pane is there in order")
    func empty() {
        for query in ["", "  \n"] {
            let search = SettingsSearch(query)
            #expect(!search.isActive)
            #expect(search.matches.map(\.tab) == SettingsTab.allCases)
            #expect(search.matches.flatMap(\.items).isEmpty)
        }
    }

    @Test("Every pane is found by its name", arguments: SettingsTab.allCases)
    func panes(tab: SettingsTab) {
        #expect(SettingsSearch(tab.title).matches.contains { $0.tab == tab })
    }

    @Test("Every pane has something to find, and each thing is found by its title in its own pane")
    func items() {
        for tab in SettingsTab.allCases {
            #expect(SettingsItem.all.contains { $0.tab == tab }, "\(tab)")
        }
        #expect(Set(SettingsItem.all).count == SettingsItem.all.count)
        for item in SettingsItem.all {
            let match = SettingsSearch(item.title).matches.first { $0.tab == item.tab }
            #expect(match?.items.contains(item) == true, "\(item.title)")
        }
    }

    @Test("Case, accents and the order of the words do not matter")
    func words() {
        for query in ["FONT code", "code font", "fönt códe"] {
            #expect(SettingsSearch(query).matches.first?.items.first == .codeFont, "\(query)")
        }
        // The editor has no pane of its own, and its settings are still found by its name.
        #expect(SettingsSearch("editor").matches.first { $0.tab == .appearance }?.items == [
            .codeFont, .codeSize, .codeLineSpacing, .ligatures, .tabWidth, .indentWithSpaces, .softWrap, .lineNumbers, .invisibles,
            .openFiles,
        ])
        // Another word for it, and the name of its pane to say which.
        #expect(SettingsSearch("dictation").matches.contains { $0.items.contains(.voiceInput) })
        #expect(SettingsSearch("editor points").matches.map(\.items) == [[.codeSize]])
        #expect(SettingsSearch("double click").matches.map(\.items) == [[.openFiles]])
        #expect(SettingsSearch("staged").matches.map(\.items) == [[.detailsComparison]])
        #expect(SettingsSearch("git folder").matches.contains { $0.items.contains(.worktreeFolder) })
    }

    @Test("No title or pane names a ticket")
    func noTickets() {
        let words = SettingsItem.all.map(\.title) + SettingsTab.allCases.flatMap { [$0.title, $0.subtitle] }
        #expect(words.filter { $0.contains("COCO-") }.isEmpty)
    }

    @Test("What is nowhere finds nothing")
    func nothing() {
        let search = SettingsSearch("zebra")
        #expect(search.isActive)
        #expect(search.matches.isEmpty)
    }

    @Test("Each pane is in one group")
    func groups() {
        #expect(SettingsGroup.allCases.flatMap(\.tabs) == SettingsTab.allCases)
    }
}
