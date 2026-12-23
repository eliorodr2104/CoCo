#if os(macOS)
import SwiftUI

/// The previews of the files attached in this window, in memory only: a draft from an earlier launch has
/// them read again from the files themselves.
@Observable
@MainActor
final class AttachmentPreviews {

    /// Enough for every draft being written; past it the oldest go back to a plain card.
    static let limit = 64

    private var made: [MessageAttachment.ID: AttachmentPreview] = [:]

    @ObservationIgnored
    private var reading: Set<MessageAttachment.ID> = []

    @ObservationIgnored
    private var order: [MessageAttachment.ID] = []

    subscript(attachment: MessageAttachment) -> AttachmentPreview {
        made[attachment.id] ?? AttachmentPreview(attachment)
    }

    /// Reads each file not read yet in turn, so a folder's worth of them never crowds the machine. It comes back once
    /// they are read, or after a quarter of a second, and then the late ones fill their cards when ready.
    func read(_ files: [(attachment: MessageAttachment, source: AttachmentSource)]) async {
        let files = files.filter { made[$0.attachment.id] == nil && !reading.contains($0.attachment.id) }
        guard !files.isEmpty else { return }

        reading.formUnion(files.map(\.attachment.id))
        let (done, signal) = AsyncStream.makeStream(of: Void.self)
        Task {
            for file in files {
                let preview = await AttachmentPreviewReader.read(file.source, for: file.attachment)
                keep(preview, for: file.attachment)
                reading.remove(file.attachment.id)
            }
            signal.finish()
        }
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            signal.finish()
        }
        for await _ in done {}
    }

    func keep(_ preview: AttachmentPreview, for attachment: MessageAttachment) {
        let isNew = withAnimation(.easeOut(duration: 0.2)) {
            made.updateValue(preview, forKey: attachment.id) == nil
        }
        if isNew {
            order.append(attachment.id)
        }
        if order.count > Self.limit {
            made.removeValue(forKey: order.removeFirst())
        }
    }
}
#endif
