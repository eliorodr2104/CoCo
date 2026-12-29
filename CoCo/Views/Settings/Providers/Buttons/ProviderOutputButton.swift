#if os(macOS)
import AppKit
import SwiftUI

/// Shows all a tool said behind a line that tells it in short.
struct ProviderOutputButton: View {

    let output: String

    @State
    private var isShown = false

    var body: some View {
        ProviderIconButton(title: "Show what it said", symbol: "text.alignleft", look: .inset) { isShown = true }
            .popover(isPresented: $isShown, arrowEdge: .bottom) {
                ScrollView {
                    Text(output)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .padding(.trailing, ProviderIconButton.side)
                }
                .frame(width: 440)
                .frame(maxHeight: 260)
                .fixedSize(horizontal: false, vertical: true)
                .overlay(alignment: .topTrailing) {
                    ProviderIconButton(title: "Copy", symbol: "doc.on.doc", look: .inset) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(output, forType: .string)
                    }
                    .padding(8)
                }
            }
    }
}
#endif
