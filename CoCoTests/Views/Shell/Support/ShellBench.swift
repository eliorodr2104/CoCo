#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The app's window with its toolbar, on no screen, over a model that keeps nothing.
@MainActor
final class ShellBench {

    /// AppKit would bring a window with a title bar back to the screen.
    private final class FarWindow: NSWindow {

        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }

    let model : ShellModel
    let window: NSWindow

    /// `client` is the agent of every chat in it, if there is one.
    init(
        engine: any TerminalEngine,
        client: (any ProviderClientProtocol)? = nil,
        size  : CGSize = CGSize(width: 1300, height: 760)
    ) {
        model  = Self.makeModel(terminals: TerminalRegistry(engine: engine), client: client)
        window = FarWindow(
            contentRect: CGRect(x: -6000, y: -6000, width: size.width, height: size.height),
            styleMask  : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing    : .buffered,
            defer      : false
        )
        window.isReleasedWhenClosed       = false
        window.animationBehavior          = .none
        window.titleVisibility            = .hidden
        window.titlebarAppearsTransparent = true
        window.contentViewController      = NSHostingController(rootView: ShellView(model: model))
        window.setFrame(CGRect(x: -6000, y: -6000, width: size.width, height: size.height), display: true)
    }

    static func makeModel(
        terminals: TerminalRegistry,
        client   : (any ProviderClientProtocol)? = nil
    ) -> ShellModel {
        let bridge = ProviderPermissionBridge()
        let model  = ShellModel(
            services: AppServices(
                permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
                permissionBridge : bridge,
                acpRegistry      : client.map { client in
                    ProviderRegistry(
                        profiles         : [client.provider: ProviderProfile(provider: client.provider, bridge: .acp, executable: "agent")],
                        permissionHandler: bridge,
                        clientFactory    : { _, _, _ in client }
                    )
                },
                profileStore     : ProviderProfileStore(fileURL: nil),
                mcpStore         : MCPServerStore(fileURL: nil),
                preferencesStore : PreferencesStore(fileURL: nil),
                shortcutStore    : ShortcutBindingsStore(fileURL: nil),
                conversationStore: DurableConversationStore(storageURL: nil),
                usageLedger      : UsageLedger(fileURL: nil),
                importedUsage    : UsageLedger(fileURL: nil),
                attachmentStore  : AttachmentStore(folder: FileManager.default.temporaryDirectory.appending(path: "coco-shell-\(UUID().uuidString)")),
                cliProxy         : CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil)),
                terminals        : terminals,
                stateURL         : nil
            )
        )
        model.services.isOnboardingPresented = false
        model.onboarding.isCompleted         = true
        return model
    }

    /// Opens a new chat in a project of its own, in `folder`.
    static func openChat(in folder: URL, of model: ShellModel) {
        // The preview's sample chat has the place of the new one.
        model.sidebar.removeThread(model.conversation.conversationID)
        model.sidebar.draftProjectID = model.sidebar.addProject(from: folder).id
        model.startNewThread()
    }

    func wait(
        sourceLocation: SourceLocation = #_sourceLocation,
        until isDone  : () throws -> Bool
    ) async throws {
        try await TerminalBench.wait(sourceLocation: sourceLocation) {
            window.contentView?.layoutSubtreeIfNeeded()
            return try isDone()
        }
    }

    /// Lets a column that opens or closes come to its end. SwiftUI writes there whether it is open, over what was set
    /// on the way.
    func rest() async throws {
        let end = ContinuousClock.now + .milliseconds(700)
        try await wait { ContinuousClock.now > end }
    }

    /// Where the toolbar's items are in the window, from its top left corner.
    var toolbarItems: [CGRect] {
        (window.toolbar?.visibleItems ?? []).compactMap(\.view).map { view in
            let frame = view.convert(view.bounds, to: nil)
            return CGRect(x: frame.minX, y: window.frame.height - frame.maxY, width: frame.width, height: frame.height)
        }
    }

    func close() async {
        window.close()
        await model.terminals.shutdownAll()
    }
}
#endif
