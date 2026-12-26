#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("The permissions, in the composer's glass", .serialized)
struct ComposerPermissionPanelTests {

    private func composer(_ modes: PermissionModes = .claude) -> ComposerViewModel {
        let model = ComposerViewModel(recipient: "CoCo")
        model.permissionModesByProvider[model.modelSelection.provider] = modes
        return model
    }

    @Test("One browser is open at a time, and closing one that is not leaves the one that is")
    func oneAtATime() {
        let model = composer()
        #expect(model.openPanel == nil)
        model.isBrowsingPermissions = true
        #expect(model.openPanel == .permissions)

        model.isBrowsingModels = true
        #expect(model.openPanel == .models && !model.isBrowsingPermissions)
        model.isBrowsingPermissions = false
        #expect(model.openPanel == .models)

        model.isBrowsingPermissions = true
        #expect(model.openPanel == .permissions && !model.isBrowsingModels && !model.isBrowsingProjects)
        model.openPanel = nil
        #expect(!model.isBrowsingPermissions)
    }

    @Test("Choosing a mode closes it, and so does another chat's draft")
    func closes() {
        let model = composer()
        model.isBrowsingPermissions = true
        model.selectPermissionMode("plan")
        #expect(model.openPanel == nil)
        #expect(model.modelSelection.permissionMode == "plan")

        model.isBrowsingPermissions = true
        model.applyDraft(composer().captureDraft())
        #expect(model.openPanel == nil)
    }

    @Test("The modes where an agent asks for nothing are still left out")
    func staysCautious() {
        #expect(PermissionModes.claude.offered.map(\.id) == ["default", "acceptEdits", "plan"])
        #expect(PermissionModes.codex.offered.map(\.id) == ["on-request", "untrusted"])
    }

    @Test("The arrows go from the mode in use, around at both ends, and Return or Space chooses", arguments: [
        ([125], 36, "acceptEdits"), ([125, 125], 49, "plan"), ([126], 36, "plan"), ([125, 125, 125, 125], 36, "acceptEdits"), ([], 36, nil),
    ] as [([UInt16], UInt16, String?)])
    func keyboard(arrows: [UInt16], choice: UInt16, mode: String?) async throws {
        let model  = composer()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ConversationComposer(
            viewModel: model, sendsWithCommandReturn: false, onSend: {}, onStop: {}, onAttach: { _ in }
        ).frame(maxHeight: .infinity, alignment: .bottom))
        defer { window.close() }
        window.contentView?.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.permissionButtonFrame.width > 0)

        model.isBrowsingPermissions = true
        try await Task.sleep(for: .milliseconds(600))
        for key in arrows + [choice] { try await press(key, in: window) }

        #expect(model.modelSelection.permissionMode == mode)
        #expect(model.openPanel == nil)
        // The words of the draft have the keyboard again.
        try await Task.sleep(for: .milliseconds(200))
        #expect(window.firstResponder is NSTextView)
    }

    private func press(_ code: UInt16, in window: NSWindow) async throws {
        let characters = [125: "\u{F701}", 126: "\u{F700}", 36: "\r", 49: " "][code] ?? ""
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            window.sendEvent(try #require(NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: code
            )))
        }
        try await Task.sleep(for: .milliseconds(60))
    }
}
#endif
