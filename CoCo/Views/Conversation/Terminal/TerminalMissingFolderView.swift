#if os(macOS)
import SwiftUI

/// Why a command was not run: in any other folder than the project's it could do harm.
struct TerminalMissingFolderView: View {

    let command       : String?
    let folder        : URL?
    let onChooseFolder: (() -> Void)?
    let onClose       : () -> Void

    private var message: String {
        if let folder {
            "\((folder.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath) isn’t there."
        } else {
            "This chat’s project has no folder on this Mac."
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(command == nil ? "No folder to open a terminal in" : "The command wasn’t run")
                    .font(.system(size: 13, weight: .medium))
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                if let command {
                    Text(command)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
            }

            Spacer(minLength: 8)

            if let onChooseFolder {
                Button("Choose Folder…") {
                    onClose()
                    onChooseFolder()
                }
                .controlSize(.small)
            }
            GlyphButton(symbol: "xmark", label: "Close", help: "Close", action: onClose)
        }
        .padding(.leading, 16)
        .padding(.trailing, 9)
        .padding(.vertical, 13)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }
}
#endif
