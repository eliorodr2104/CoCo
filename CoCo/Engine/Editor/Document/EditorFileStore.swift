import CryptoKit
import Foundation

/// Reads and writes the files of a project for the editor, away from the main actor.
///
/// Each time, a file has to be where it was found first, inside its project: a link put in its way since is not
/// followed. At one file only one thing goes on at a time, whoever asks.
nonisolated final class EditorFileStore: Sendable {

    /// The largest file that is opened, in bytes.
    static let sizeLimit = 5 * 1_024 * 1_024

    /// The longest line that is opened, in characters. A line is laid out whole at every key: one twice as long as this
    /// takes 0.4 s each time.
    static let lineLimit = 10_000

    /// How often a file that others write at the same moment is tried again.
    private static let attempts = 5

    let sizeLimit: Int

    /// How long a file is left alone after others wrote it, for them to be done.
    private let quiet    : TimeInterval
    private let gate     = FileWriteGate()
    /// Told of each file that is about to be replaced, once everything was checked. For the tests.
    private let willWrite: (@Sendable (ProjectFile) async -> Void)?

    init(
        sizeLimit: Int = EditorFileStore.sizeLimit,
        quiet    : TimeInterval = 0.05,
        willWrite: (@Sendable (ProjectFile) async -> Void)? = nil
    ) {
        self.sizeLimit = sizeLimit
        self.quiet     = quiet
        self.willWrite = willWrite
    }

    /// Where `url` really is, which has to be in the project of `folder`.
    @concurrent
    func locate(
        _ url    : URL,
        in folder: URL
    ) async throws(EditorFileProblem) -> ProjectFile {
        try Self.place(of: url, in: folder)
    }

    @concurrent
    func read(_ file: ProjectFile) async throws(EditorFileProblem) -> DiskText {
        try await gate.run(at: file.path) { () async throws(EditorFileProblem) -> DiskText in
            let disk = try await settled(file, known: nil, limit: sizeLimit)
            guard !Self.hasLongLine(disk.text) else { throw .longLine }

            return disk
        }
    }

    /// Brings the editor's text and the file together. What the editor changed is written only over the file it was
    /// told of: had others written it meanwhile, both sides are merged and the editor takes that first.
    @concurrent
    func sync(
        _ file   : ProjectFile,
        from base: EditorBaseline,
        local    : String
    ) async throws(EditorFileProblem) -> EditorSync {
        try await gate.run(at: file.path) { () async throws(EditorFileProblem) -> EditorSync in
            for _ in 0..<Self.attempts {
                // One that was opened may grow. It is the opening that has to be quick.
                let disk = try await settled(file, known: base, limit: sizeLimit * 4)
                if disk.digest != base.digest || !base.isWhole {
                    try Self.checkLines(of: disk, over: local)
                    let merge = LineMerge(base: base.text, local: local, external: disk.text)
                    guard merge.hunks.isEmpty, merge.conflicts.isEmpty else { return .merged(merge, disk) }
                }

                let data   = Self.data(of: local, in: disk.form)
                let digest = SHA256.hash(data: data)
                guard digest != disk.digest else { return .same(disk) }
                // Others may have left lines that end in another way. That alone is nothing to write it for.
                guard !disk.form.hasPairs || !local.utf8.elementsEqual(disk.text.utf8) else { return .same(disk) }

                await willWrite?(file)
                if let stamp = try Self.replace(file, disk, with: data) {
                    return .same(
                        DiskText(
                            text      : local,
                            stamp     : stamp,
                            digest    : digest,
                            form      : disk.form,
                            isWritable: true
                        )
                    )
                }
            }
            throw .busy
        }
    }

    /// Writes a file that is gone where it was, if nothing is there.
    @concurrent
    func restore(
        _ file     : ProjectFile,
        text       : String,
        form       : TextForm,
        permissions: mode_t
    ) async throws(EditorFileProblem) -> DiskText {
        try await gate.run(at: file.path) { () async throws(EditorFileProblem) -> DiskText in
            try Self.create(file, with: Self.data(of: text, in: form), permissions: permissions)
            return try Self.contents(of: file, limit: .max, known: form)
        }
    }

    /// Whether nobody wrote the file since it looked like `stamp`.
    @concurrent
    func isUntouched(
        _ file     : ProjectFile,
        since stamp: FileStamp
    ) async -> Bool {
        (try? Self.stamp(at: file.path)) == stamp
    }

    /// Has `onChange` called when the file changes, once or more, for as long as the watch is kept. While it is gone,
    /// when something does in the folder it was in, or in the closest that is left.
    @concurrent
    func watch(
        _ file  : ProjectFile,
        onChange: @escaping @Sendable () -> Void
    ) async -> FileWatch? {
        var path = file.path
        while RealPath.isInside(path, file.root) {
            if let watch = FileWatch(URL(filePath: path), onChange: onChange) { return watch }

            path = (path as NSString).deletingLastPathComponent
        }
        return nil
    }

    /// What others wrote is not to stop an editor that goes on well without it.
    private static func checkLines(
        of disk   : DiskText,
        over local: String
    ) throws(EditorFileProblem) {
        guard !hasLongLine(disk.text) || hasLongLine(local) else { throw .longLine }
    }

    private static func hasLongLine(_ text: String) -> Bool {
        var length = 0
        for byte in text.utf8 {
            // The bytes that go on with a character are not counted.
            if byte == 0x0A || byte == 0x0D { length = 0 } else if byte & 0xC0 != 0x80 { length += 1 }
            if length > lineLimit { return true }
        }
        return false
    }

    /// The file, once nobody is in the middle of writing it, as far as can be told from outside.
    private func settled(
        _ file: ProjectFile,
        known : EditorBaseline?,
        limit : Int
    ) async throws(EditorFileProblem) -> DiskText {
        for _ in 0..<10 {
            let stamp = try Self.stamp(at: file.path)
            let age   = Date().timeIntervalSince(stamp.modified)
            // One from the future is not waited for.
            guard stamp != known?.stamp, (0..<quiet).contains(age) else { break }

            try? await Task.sleep(for: .seconds(quiet - age))
        }
        return try Self.contents(of: file, limit: limit, known: known?.form)
    }
}
