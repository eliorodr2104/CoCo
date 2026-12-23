import Foundation
import Testing
@testable import CoCo

@Suite("Attachment store")
nonisolated final class AttachmentStoreTests {

    private let folder = FileManager.default.temporaryDirectory.appending(path: "coco-store-\(UUID().uuidString)")

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func pasted(_ file: String) -> MessageAttachment {
        MessageAttachment(name: "Pasted Image.png", kind: .png, byteCount: 1, file: file)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    @Test("Pasted bytes are kept and deleted; a file of the person's is never touched")
    func keepsOnlyWhatIsPasted() throws {
        let store = AttachmentStore(folder: folder.appending(path: "Attachments"))
        let image = pasted("a.png")
        try store.save(Data([1]), for: image)
        let own = folder.appending(path: "own.txt")
        try Data([2]).write(to: own)
        let linked = MessageAttachment(name: "own.txt", kind: .text, byteCount: 1, file: "b.txt", path: own.path)

        #expect(try Data(contentsOf: store.url(of: image)) == Data([1]))
        #expect(store.url(of: linked).path == own.path)
        store.remove([image, linked])
        #expect(!exists(store.url(of: image)))
        #expect(exists(own))
    }

    @Test("Pruning deletes what no draft mentions, unless it is newer than the launch")
    func prunes() throws {
        let store = AttachmentStore(folder: folder)
        let (kept, orphan) = (pasted("kept.png"), pasted("orphan.png"))
        for image in [kept, orphan] { try store.save(Data([1]), for: image) }

        store.prune(keeping: [kept], olderThan: .distantPast)
        #expect(exists(store.url(of: orphan)))
        store.prune(keeping: [kept], olderThan: .distantFuture)
        #expect(!exists(store.url(of: orphan)))
        #expect(exists(store.url(of: kept)))
    }

    @Test("A damaged name cannot lead out of the folder")
    func staysInside() {
        #expect(AttachmentStore(folder: folder).url(of: pasted("../../x.png")).deletingLastPathComponent().path == folder.path)
    }

    @Test("A draft saved before paths were kept still opens")
    func readsOlderDrafts() throws {
        let old = Data(#"{"name":"a.txt","kind":"text","byteCount":3,"file":"f.txt"}"#.utf8)
        #expect(try JSONDecoder().decode(MessageAttachment.self, from: old).path == nil)
    }
}
