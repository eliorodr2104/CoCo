#if os(macOS)
import Foundation
@testable import CoCo

extension AppServices {

    /// Services that read and write nothing of this Mac's: no files, no Keychain, no server that was not made up.
    static func isolated(
        registry: ProviderRegistry = ProviderRegistry(),
        keychain: FakeKeychain = FakeKeychain()
    ) -> AppServices {
        AppServices(
            permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
            acpRegistry      : registry,
            preferencesStore : PreferencesStore(fileURL: nil),
            shortcutStore    : ShortcutBindingsStore(fileURL: nil),
            conversationStore: DurableConversationStore(storageURL: nil),
            usageLedger      : UsageLedger(fileURL: nil),
            importedUsage    : UsageLedger(fileURL: nil),
            attachmentStore  : AttachmentStore(folder: FileManager.default.temporaryDirectory.appending(path: "CoCo-Tests")),
            cliProxy         : CLIProxyStore(
                file    : CLIProxyConfigurationFile(fileURL: nil),
                keychain: keychain.keychain,
                client  : StubServer.client()
            ),
            stateURL         : nil
        )
    }
}
#endif
