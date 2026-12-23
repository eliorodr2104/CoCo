#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// The exported usage history, for the system's save panel.
nonisolated struct UsageExportDocument: FileDocument {

    static let readableContentTypes: [UTType] = [.json]

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
#endif
