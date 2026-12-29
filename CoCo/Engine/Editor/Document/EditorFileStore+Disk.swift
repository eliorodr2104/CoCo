import CryptoKit
import Foundation

/// What is done to the disk itself. It waits for it, so never on the main actor.
nonisolated extension EditorFileStore {

    /// Before UTF-8 in files of some editors.
    private static let mark = Data([0xEF, 0xBB, 0xBF])

    static func place(
        of url   : URL,
        in folder: URL
    ) throws(EditorFileProblem) -> ProjectFile {
        guard let root = RealPath.of(folder.path(percentEncoded: false)) else { throw .missing }
        guard let path = RealPath.of(url.path(percentEncoded: false)) else {
            throw errno == EACCES ? .notPermitted : .missing
        }
        guard RealPath.isInside(path, root) else { throw .outsideProject }

        return ProjectFile(root: root, path: path)
    }

    static func stamp(at path: String) throws(EditorFileProblem) -> FileStamp {
        var status = stat()
        guard lstat(path, &status) == 0 else { throw EditorFileProblem(errno: errno) }

        return FileStamp(status)
    }

    /// The text at `file`, once it is certain that it is the project's own and that it is text.
    static func contents(
        of file: ProjectFile,
        limit  : Int,
        known  : TextForm?
    ) throws(EditorFileProblem) -> DiskText {
        try checkPlace(of: file)
        let (data, status) = try bytes(at: file.path, limit: limit)
        guard !hasNull(data) else { throw .notText }

        let hasMark = data.starts(with: mark)
        guard let text = String(validating: data.dropFirst(hasMark ? mark.count : 0), as: UTF8.self) else { throw .notText }

        // A file that had them at all lines still does when others write a few that end in another way.
        // ponytail: one that is found with both kinds is shown as it is, and there the two characters are deleted one by
        // one. Remembering how each line ends would hide them too.
        let pairs    = pairs(in: data)
        let hasPairs = pairs.isAll || pairs.isSome && known?.hasPairs == true

        let isLocked = status.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE | UF_APPEND | SF_APPEND) != 0
        return DiskText(
            text      : hasPairs ? single(text) : text,
            stamp     : FileStamp(status),
            digest    : SHA256.hash(data: data),
            form      : TextForm(hasMark: hasMark, hasPairs: hasPairs),
            // It is written by putting another in its place, which its folder has to allow too.
            isWritable: !isLocked && access(file.path, W_OK) == 0 && access(file.folder, W_OK) == 0
        )
    }

    /// What tells a file that is no text at once.
    private static func hasNull(_ data: Data) -> Bool {
        data.withUnsafeBytes { bytes in
            bytes.baseAddress.map { memchr($0, 0, bytes.count) != nil } ?? false
        }
    }

    /// Whether some of the lines, and whether all of them, end in two characters.
    private static func pairs(in data: Data) -> (isSome: Bool, isAll: Bool) {
        data.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress, memchr(start, 0x0D, bytes.count) != nil else { return (false, false) }

            var last  : UInt8 = 0
            var isSome = false
            var isAll  = true
            for byte in bytes {
                if byte == 0x0A, last == 0x0D { isSome = true } else if byte == 0x0A || last == 0x0D { isAll = false }
                last = byte
            }
            return (isSome, isSome && isAll && last != 0x0D)
        }
    }

    private static func single(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n", options: .literal)
    }

    static func data(of text: String, in form: TextForm) -> Data {
        // Some may be in the editor too, from what was pasted there.
        let text = form.hasPairs ? single(text).replacingOccurrences(of: "\n", with: "\r\n", options: .literal) : text
        return (form.hasMark ? mark : Data()) + Data(text.utf8)
    }

    /// Puts `data` in the place of the file in one step, with its permissions and all else it had. Nil when the file is
    /// not `disk` any more: it is left as the others wrote it then.
    static func replace(
        _ file   : ProjectFile,
        _ disk   : DiskText,
        with data: Data
    ) throws(EditorFileProblem) -> FileStamp? {
        try checkPlace(of: file)
        guard disk.isWritable else { throw .notPermitted }

        let folder = try temporaryFolder(for: file)
        defer { try? FileManager.default.removeItem(atPath: folder) }

        let spare = folder + "/" + file.name
        try write(data, to: spare, like: file.path, permissions: nil)

        // Others had all this time to write it too. That has to be seen before ours is in the place of theirs, and not only
        // after: an agent that reads the file in that moment finds nothing of what it just wrote, and leaves it out of all
        // it writes from then on.
        // ponytail: it is only seen after where somebody writes in the 0.1 ms the two take to change places. Nothing the
        // system has looks and moves in one step.
        let ours = try stamp(at: spare)
        let last = try stamp(at: file.path)
        if last != disk.stamp {
            guard try digest(at: file.path) == disk.digest else { return nil }
        }
        guard changePlaces(spare, file.path) else {
            guard [ENOTSUP, EINVAL].contains(errno) else { throw EditorFileProblem(errno: errno) }

            // ponytail: others could still write between this look and the rename. Only on a disk, of a server for one,
            // where two files can not change places.
            guard try digest(at: file.path) == disk.digest else { return nil }
            guard rename(spare, file.path) == 0 else { throw EditorFileProblem(errno: errno) }

            return try stamp(at: file.path)
        }
        // What came out has to be what was there a moment ago.
        guard (try? stamp(at: spare)) == last, (try? digest(at: spare)) == disk.digest else {
            giveBack(spare, to: file.path, for: ours)
            return nil
        }
        return ours
    }

    /// Puts what others wrote back in the file, from where it is kept, for what was put there in its place. Whoever wrote
    /// the file meanwhile wrote it last, and has that in it in the end.
    static func giveBack(
        _ spare  : String,
        to path  : String,
        for given: FileStamp
    ) {
        var given = given
        while let theirs = try? stamp(at: spare), changePlaces(spare, path), (try? stamp(at: spare)) != given { given = theirs }
    }

    /// In one step: there is never a moment without either of them.
    private static func changePlaces(_ one: String, _ other: String) -> Bool {
        renamex_np(one, other, UInt32(RENAME_SWAP | RENAME_NOFOLLOW_ANY)) == 0
    }

    static func create(
        _ file     : ProjectFile,
        with data  : Data,
        permissions: mode_t
    ) throws(EditorFileProblem) {
        guard let place = RealPath.of(file.folder) else { throw .missing }
        guard place == file.folder, RealPath.isInside(place, file.root) else { throw .outsideProject }

        let folder = try temporaryFolder(for: file)
        defer { try? FileManager.default.removeItem(atPath: folder) }

        let spare = folder + "/" + file.name
        try write(data, to: spare, like: nil, permissions: permissions)
        guard renamex_np(spare, file.path, UInt32(RENAME_EXCL | RENAME_NOFOLLOW_ANY)) == 0 else {
            throw errno == EEXIST ? .busy : EditorFileProblem(errno: errno)
        }
    }

    /// The file has to be where it was when it was opened. Something else in its way since, a link above all, could be
    /// anything of the person's.
    private static func checkPlace(of file: ProjectFile) throws(EditorFileProblem) {
        guard let path = RealPath.of(file.path) else { throw errno == EACCES ? .notPermitted : .missing }
        guard path == file.path, RealPath.isInside(path, file.root) else { throw .outsideProject }
    }

    /// On the disk of `file`, for a file to change places with it.
    private static func temporaryFolder(for file: ProjectFile) throws(EditorFileProblem) -> String {
        do {
            let folder = try FileManager.default.url(
                for            : .itemReplacementDirectory,
                in             : .userDomainMask,
                appropriateFor : file.url,
                create         : true
            )
            // No link is followed on the way to it either.
            guard let path = RealPath.of(folder.path(percentEncoded: false)) else { throw EditorFileProblem.missing }

            return path
        } catch let problem as EditorFileProblem {
            throw problem
        } catch {
            throw .failed(error.localizedDescription)
        }
    }

    private static func write(
        _ data     : Data,
        to path    : String,
        like source: String?,
        permissions: mode_t?
    ) throws(EditorFileProblem) {
        let target = open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard target >= 0 else { throw EditorFileProblem(errno: errno) }
        defer { close(target) }

        // Before the text, which makes the file new: with the old dates, what builds the project would not see a change.
        if let source {
            let original = open(source, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
            guard original >= 0 else { throw EditorFileProblem(errno: errno) }
            defer { close(original) }
            guard fcopyfile(original, target, nil, copyfile_flags_t(COPYFILE_METADATA)) == 0 else {
                throw EditorFileProblem(errno: errno)
            }
        }
        if let permissions {
            guard fchmod(target, permissions) == 0 else { throw EditorFileProblem(errno: errno) }
        }

        var written = 0
        while written < data.count {
            let count = data.withUnsafeBytes { bytes in
                Darwin.write(target, bytes.baseAddress?.advanced(by: written), bytes.count - written)
            }
            guard count >= 0 else {
                if errno == EINTR { continue }
                throw EditorFileProblem(errno: errno)
            }
            written += count
        }
        // An empty text writes nothing, and would keep the old date.
        guard futimens(target, nil) == 0, fsync(target) == 0 else { throw EditorFileProblem(errno: errno) }
    }

    private static func digest(at path: String) throws(EditorFileProblem) -> SHA256Digest {
        SHA256.hash(data: try bytes(at: path, limit: .max).data)
    }

    /// All of a file at once. One that is written meanwhile is read again.
    private static func bytes(
        at path: String,
        limit  : Int
    ) throws(EditorFileProblem) -> (data: Data, status: stat) {
        // Not waiting at something that is no file, as a pipe would have it.
        let descriptor = open(path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { throw EditorFileProblem(errno: errno) }
        defer { close(descriptor) }

        var data   = Data()
        var status = stat()
        for _ in 0..<3 {
            guard fstat(descriptor, &status) == 0 else { throw EditorFileProblem(errno: errno) }
            guard status.st_mode & S_IFMT == S_IFREG else { throw .notAFile }
            guard status.st_size <= limit else { throw .tooLarge(limit: limit) }

            let before = FileStamp(status)
            data = Data(count: Int(status.st_size))
            var place = 0
            while place < data.count {
                let count = data.withUnsafeMutableBytes { bytes in
                    pread(descriptor, bytes.baseAddress?.advanced(by: place), bytes.count - place, off_t(place))
                }
                guard count >= 0 else {
                    if errno == EINTR { continue }
                    throw EditorFileProblem(errno: errno)
                }
                guard count > 0 else { break }

                place += count
            }
            data.count = place
            guard fstat(descriptor, &status) == 0 else { throw EditorFileProblem(errno: errno) }
            guard FileStamp(status) != before else { break }
        }
        return (data, status)
    }
}
