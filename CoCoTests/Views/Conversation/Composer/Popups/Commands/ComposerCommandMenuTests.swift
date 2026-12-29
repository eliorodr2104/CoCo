#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@MainActor
struct ComposerCommandMenuTests {

    private func makeComposer(_ names: [String] = ["compact", "context", "review"]) -> ComposerViewModel {
        let composer = ComposerViewModel(recipient: "CoCo", modelSelection: ModelSelection(provider: .claudeCode, model: "m"))
        composer.offerCommands(names.compactMap { AgentCommand(name: $0) }, of: .claudeCode)
        return composer
    }

    @Test("The menu follows the word after the slash, and is gone with the first space")
    func followsTheDraft() {
        let composer = makeComposer()
        #expect(composer.openPanel == nil)
        composer.typedDraft = "/"
        #expect(composer.openPanel == .commands)
        #expect(composer.commandMenu.matches.count == 3)
        composer.typedDraft = "/co"
        #expect(composer.commandMenu.matches.map(\.name) == ["compact", "context"])
        composer.typedDraft = "/co "
        #expect(composer.openPanel == nil)
        composer.typedDraft = "/usr/bin"
        #expect(composer.openPanel == nil)
    }

    @Test("Arrows go around, Return and Tab write a command and nothing is sent; a whole name is left to be sent")
    func takesKeys() {
        let menu = makeComposer().commandMenu
        var chosen: [String] = []
        func press(_ key: ComposerTextView.PopupKey) -> Bool { menu.press(key) { chosen.append($0.name) } }
        #expect(!press(.run))
        menu.follow("/co")
        #expect(press(.up))
        #expect(press(.run))
        #expect(press(.down))
        #expect(press(.complete))
        #expect(chosen == ["context", "compact"])
        menu.follow("/compact")
        #expect(!press(.run))
        #expect(chosen.count == 2)
    }

    @Test("The pointer and the arrows move the same highlight, and other results begin at the first again")
    func followsThePointer() {
        let menu = makeComposer().commandMenu
        menu.follow("/")
        menu.point(at: 2)
        #expect(menu.highlighted == 2 && menu.isPointed)
        menu.point(at: 3)
        menu.point(at: -1)
        #expect(menu.highlighted == 2)
        #expect(menu.press(.up) { _ in })
        #expect(menu.highlighted == 1 && !menu.isPointed)
        menu.follow("/r")
        #expect(menu.highlighted == 0 && !menu.isPointed)
    }

    @Test("Closed, it stays closed for this word and comes back for the next")
    func staysClosed() {
        let composer = makeComposer()
        composer.typedDraft = "/c"
        composer.openPanel  = nil
        #expect(composer.openPanel == nil)
        composer.typedDraft = "/co"
        #expect(composer.openPanel == nil)
        composer.typedDraft = ""
        composer.typedDraft = "/"
        #expect(composer.openPanel == .commands)
    }

    @Test("Another agent's commands are not offered, nor another chat's, and late ones appear under the slash")
    func forgetsStaleCommands() {
        let composer = makeComposer()
        composer.typedDraft = "/"
        composer.selectModel(ModelSelection(provider: .codex, model: "m"))
        #expect(composer.openPanel == nil)
        composer.selectModel(ModelSelection(provider: .claudeCode, model: "m"))
        #expect(composer.openPanel == .commands)
        composer.applyDraft(ThreadDraft(text: "/", modelSelection: ModelSelection(provider: .claudeCode, model: "m")))
        #expect(composer.openPanel == nil)
        composer.typedDraft = ""
        composer.typedDraft = "/"
        #expect(composer.openPanel == nil)
        composer.offerCommands([AgentCommand(name: "late")].compactMap(\.self), of: .claudeCode)
        #expect(composer.commandMenu.matches.map(\.name) == ["late"])
    }
}
#endif
