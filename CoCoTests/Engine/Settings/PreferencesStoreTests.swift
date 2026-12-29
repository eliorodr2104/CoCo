import Foundation
import Testing
@testable import CoCo

struct PreferencesStoreTests {

    @Test("Agents that are off stay off, and a file from before there was a switch has all of them on")
    func disabledProviders() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-disabled-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "preferences.json")
        #expect(AppPreferences().disabledProviders.isEmpty)

        var preferences = AppPreferences()
        preferences.showsUsageOnNewChat = true
        preferences.disabledProviders   = [.codex, .gemini]
        try await PreferencesStore(fileURL: file).saveApp(preferences)
        let reloaded = PreferencesStore(fileURL: file)
        await reloaded.load()
        #expect(await reloaded.appPreferences() == preferences)

        let old = try JSONDecoder().decode(AppPreferences.self, from: Data(#"{"showsUsageOnNewChat":true}"#.utf8))
        #expect(old.disabledProviders.isEmpty && old.showsUsageOnNewChat)
        // One that a later version added costs nothing else.
        let newer = try JSONDecoder().decode(AppPreferences.self, from: Data(#"{"showsUsageOnNewChat":true,"disabledProviders":["codex","someday"]}"#.utf8))
        #expect(newer.disabledProviders == [.codex] && newer.showsUsageOnNewChat)
    }

    @Test("The editor's settings come back, and a file without them, or with a width there is not, has the defaults")
    func editorPreferences() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "coco-editor-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "preferences.json")

        var preferences = AppPreferences()
        preferences.editor.usesLigatures     = false
        preferences.editor.tabWidth          = 2
        preferences.editor.indentsWithSpaces = false
        preferences.editor.wrapsLines        = false
        preferences.editor.showsLineNumbers  = false
        preferences.editor.showsInvisibles   = true
        preferences.editor.opensTabsWithOneClick = true
        try await PreferencesStore(fileURL: file).saveApp(preferences)
        let reloaded = PreferencesStore(fileURL: file)
        await reloaded.load()
        #expect(await reloaded.appPreferences() == preferences)

        func editor(_ json: String) throws -> EditorPreferences {
            try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8)).editor
        }
        // As the editor was before there was anything to set.
        let old = try editor(#"{"showsUsageOnNewChat":true}"#)
        #expect(old == EditorPreferences() && old.step == "    ")
        #expect(old.usesLigatures && old.wrapsLines && old.showsLineNumbers && !old.showsInvisibles && !old.opensTabsWithOneClick)
        let some = try editor(#"{"editor":{"tabWidth":0,"wrapsLines":false}}"#)
        #expect(some.tabWidth == 4 && !some.wrapsLines && some.showsLineNumbers)
    }

    @Test("Persists device settings and project overrides with ResolvedSetting provenance")
    func persistsAndResolvesOverrides() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-preferences-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("preferences.json")
        let projectID = UUID()
        let otherProjectID = UUID()

        let store = PreferencesStore(fileURL: fileURL)
        let device = ConversationPreferences(
            bodyPointSize: 16,
            fontFamily: "SF Mono",
            showsTimes: false,
            opensToolSteps: true,
            sendsWithCommandReturn: true
        )
        try await store.saveDevice(device)

        let override = ProjectSettingsOverride(
            projectID: projectID,
            preferredProvider: .claudeCode,
            opensToolSteps: false,
            showsTimes: nil,
            sendsWithCommandReturn: false
        )
        try await store.saveOverride(override)

        let reloaded = PreferencesStore(fileURL: fileURL)
        let loaded = await reloaded.load()
        #expect(loaded.device == device)
        #expect(loaded.overrides[projectID] == override)

        let projectResolved = await reloaded.resolve(projectID: projectID)
        #expect(
            projectResolved.preferredProvider == ResolvedSetting(
                value: .claudeCode,
                source: .project,
                inheritedValue: nil,
                isOverridden: true
            )
        )
        #expect(
            projectResolved.opensToolSteps == ResolvedSetting(
                value: false,
                source: .project,
                inheritedValue: true,
                isOverridden: true
            )
        )
        #expect(
            projectResolved.showsTimes == ResolvedSetting(
                value: false,
                source: .device,
                inheritedValue: false,
                isOverridden: false
            )
        )
        #expect(
            projectResolved.sendsWithCommandReturn == ResolvedSetting(
                value: false,
                source: .project,
                inheritedValue: true,
                isOverridden: true
            )
        )
        #expect(projectResolved.effectivePreferences == ConversationPreferences(
            bodyPointSize: 16,
            fontFamily: "SF Mono",
            showsTimes: false,
            opensToolSteps: false,
            sendsWithCommandReturn: false
        ))

        let otherResolved = await reloaded.resolve(projectID: otherProjectID)
        #expect(otherResolved.opensToolSteps.isOverridden == false)
        #expect(otherResolved.opensToolSteps.source == .device)
        #expect(otherResolved.opensToolSteps.value == true)
    }

    @Test("Saving empty override or resetting removes the project entry")
    func emptyOverrideAndResetRemoveEntry() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-preferences-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("preferences.json")
        let projectA = UUID()
        let projectB = UUID()

        let store = PreferencesStore(fileURL: fileURL)
        try await store.saveOverride(ProjectSettingsOverride(projectID: projectA, showsTimes: false))
        try await store.saveOverride(ProjectSettingsOverride(projectID: projectB, opensToolSteps: true))

        try await store.saveOverride(ProjectSettingsOverride(projectID: projectA))
        try await store.resetOverride(for: projectB)

        let reloaded = PreferencesStore(fileURL: fileURL)
        let loaded = await reloaded.load()
        #expect(loaded.overrides.isEmpty)
    }

    @Test("Falls back to defaults when JSON file is missing or malformed")
    func fallsBackSafelyOnMalformedJSON() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-preferences-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("preferences.json")
        let store = PreferencesStore(fileURL: fileURL)

        let missing = await store.load()
        #expect(missing.device == ConversationPreferences())
        #expect(missing.overrides.isEmpty)

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        try Data("{not valid json".utf8).write(to: fileURL)

        let malformed = await store.load()
        #expect(malformed.device == ConversationPreferences())
        #expect(malformed.overrides.isEmpty)
    }

    @Test("Persists app preferences and defaults them for files written before they existed")
    func persistsAppPreferences() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-preferences-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("preferences.json")
        var app = AppPreferences()
        app.showsUsageOnNewChat = true
        app.diffLayout = .sideBySide
        app.detailsComparison = .mainBranch
        try await PreferencesStore(fileURL: fileURL).saveApp(app)

        let reloaded = PreferencesStore(fileURL: fileURL)
        await reloaded.load()
        #expect(await reloaded.appPreferences() == app)

        let legacy = """
        {"device":{"bodyPointSize":14,"fontFamily":"","showsTimes":true,"opensToolSteps":false,\
        "sendsWithCommandReturn":false},"projectOverrides":{}}
        """
        try Data(legacy.utf8).write(to: fileURL)
        await reloaded.load()
        #expect(await reloaded.appPreferences() == AppPreferences())
        #expect(await reloaded.didRecoverFromMalformedFile() == false)
    }
}
