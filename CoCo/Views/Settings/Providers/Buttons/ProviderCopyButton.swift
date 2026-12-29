#if os(macOS)
import AppKit
import SwiftUI

/// Puts `text` on the pasteboard, and shows for a moment that it is there.
struct ProviderCopyButton: View {

    let title: String
    let text : String

    @State
    private var copies = 0

    @State
    private var isCopied = false

    var body: some View {
        ProviderIconButton(
            title : isCopied ? "Copied" : title,
            symbol: isCopied ? "checkmark" : "doc.on.doc",
            look  : .inset
        ) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copies  += 1
            isCopied = true
            AccessibilityNotification.Announcement("Copied").post()
        }
        .task(id: copies) {
            guard isCopied else { return }

            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { isCopied = false }
        }
    }
}
#endif
