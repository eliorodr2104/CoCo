import SwiftUI

/// In place of the files of a project whose folder is not known, or not there any more.
struct SidebarFolderNote: View {

    let words         : String
    let onChooseFolder: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(words)
                .font(.system(size: 12))
                .foregroundStyle(SidebarInk.quiet)
            Button("Choose Folder…", action: onChooseFolder)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
