import Foundation

/// Knows where an attached file is. A file from the disk stays where it was; a pasted image has no other
/// home, so its bytes are kept in `folder` until its message reaches the agent or it is taken out of the draft.
///
/// Every call but `url(of:)` touches the disk: make them off the main thread.
nonisolated struct AttachmentStore: Sendable {

    let folder: URL

    func url(of attachment: MessageAttachment) -> URL {
        if let path = attachment.path {
            return URL(fileURLWithPath: path)
        }
        // Only the name: one read from a damaged file must not lead out of the folder.
        return folder.appending(path: (attachment.file as NSString).lastPathComponent, directoryHint: .notDirectory)
    }

    func save(_ data: Data, for attachment: MessageAttachment) throws(CocoaError) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url(of: attachment), options: .atomic)
        } catch {
            throw error as? CocoaError ?? CocoaError(.fileWriteUnknown)
        }
    }

    /// Deletes the bytes kept for `attachments`. The files that came from the disk are never touched.
    func remove(_ attachments: [MessageAttachment]) {
        for attachment in attachments where attachment.path == nil {
            try? FileManager.default.removeItem(at: url(of: attachment))
        }
    }

    /// Deletes what no draft or message mentions any more, such as an image pasted in a chat that was deleted.
    /// Files newer than `date` are left alone: their draft may be on its way.
    func prune(
        keeping attachments: [MessageAttachment],
        olderThan date     : Date
    ) {
        let kept  = Set(attachments.map { url(of: $0).lastPathComponent })
        let files = try? FileManager.default.contentsOfDirectory(
            at                        : folder,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )
        for file in files ?? [] where !kept.contains(file.lastPathComponent) {
            let values = try? file.resourceValues(forKeys: [.contentModificationDateKey])
            if let changed = values?.contentModificationDate, changed < date {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
