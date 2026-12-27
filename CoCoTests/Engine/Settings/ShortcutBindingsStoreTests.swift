import Foundation
import Testing
@testable import CoCo

struct ShortcutBindingsStoreTests {

    private let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("coco-shortcuts-tests-\(UUID().uuidString)", isDirectory: true)

    private var fileURL: URL { tempDir.appendingPathComponent("shortcuts.json") }

    private let custom = ShortcutBinding(key: "j", modifiers: [.command, .shift])

    @Test("Persists a custom binding and reloads it")
    func persistsAndReloads() async throws {
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try await ShortcutBindingsStore(fileURL: fileURL).set(custom, for: .newChat)

        let loaded = await ShortcutBindingsStore(fileURL: fileURL).load()
        #expect(loaded[.newChat] == custom)
        #expect(loaded[.stopTurn] == ShortcutAction.stopTurn.defaultBinding)
    }

    @Test("Refuses conflicts, reserved keys, bare keys, and fixed actions")
    func refusesInvalidBindings() async throws {
        let store = ShortcutBindingsStore(fileURL: nil)

        await #expect(throws: ShortcutBindingError.conflict(.stopTurn)) {
            try await store.set(ShortcutAction.stopTurn.defaultBinding, for: .newChat)
        }
        await #expect(throws: ShortcutBindingError.reserved) {
            try await store.set(ShortcutBinding(key: "q", modifiers: .command), for: .newChat)
        }
        await #expect(throws: ShortcutBindingError.missingModifier) {
            try await store.set(ShortcutBinding(key: "j", modifiers: .shift), for: .newChat)
        }
        await #expect(throws: ShortcutBindingError.notRecordable) {
            try await store.set(custom, for: .commandPalette)
        }
        #expect(await store.bindings() == ShortcutBindingsStore.defaults)
    }

    @Test("No two actions have the same default, and none has a key of the File menu, which nobody can take either")
    func keepsDefaultsApart() async {
        let defaults = ShortcutAction.allCases.map(\.defaultBinding)
        #expect(Set(defaults).count == defaults.count)
        #expect(ShortcutBinding.reserved.isDisjoint(with: defaults))

        let store = ShortcutBindingsStore(fileURL: nil)
        for binding in [ShortcutBinding(key: "s", modifiers: .command), ShortcutBinding(key: "w", modifiers: [.command, .shift])] {
            await #expect(throws: ShortcutBindingError.reserved) {
                try await store.set(binding, for: .newChat)
            }
        }
    }

    @Test("Resets one action, and refuses when its default was taken")
    func resetsSingleAction() async throws {
        let store = ShortcutBindingsStore(fileURL: nil)
        try await store.set(custom, for: .newChat)
        try await store.set(ShortcutAction.newChat.defaultBinding, for: .focusComposer)

        await #expect(throws: ShortcutBindingError.conflict(.focusComposer)) {
            try await store.reset(.newChat)
        }

        try await store.reset(.focusComposer)
        let restored = try await store.reset(.newChat)
        #expect(restored == ShortcutBindingsStore.defaults)
    }

    @Test("Reset all restores and persists the defaults")
    func resetsAll() async throws {
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ShortcutBindingsStore(fileURL: fileURL)
        try await store.set(custom, for: .newChat)
        try await store.resetAll()

        let loaded = await ShortcutBindingsStore(fileURL: fileURL).load()
        #expect(loaded == ShortcutBindingsStore.defaults)
    }

    @Test("Falls back to defaults on malformed JSON")
    func fallsBackOnMalformedJSON() async throws {
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: fileURL)

        let store = ShortcutBindingsStore(fileURL: fileURL)
        let loaded = await store.load()
        #expect(loaded == ShortcutBindingsStore.defaults)
        #expect(await store.didRecoverFromMalformedFile)
    }
}
