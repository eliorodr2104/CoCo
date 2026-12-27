#if os(macOS)
import AppKit
import Observation

/// A file that is open: its text, how much of that is saved, and what others did to it meanwhile.
///
/// A person and an agent write the same file at the same time. What each does is told from the text they last had in
/// common, and is brought together line by line: only lines both changed wait for the person, and only this file does.
/// Everything that touches the disk goes through `sync`, one at a time.
@Observable
@MainActor
final class EditorDocument: Identifiable {

    enum Phase: Hashable {
        case opening
        case open
        case failed(EditorFileProblem)
    }

    /// Enough for all that is in sight. The older ones are forgotten.
    private static let hunkLimit = 64

    let id = UUID()
    /// The file as it was asked for. `file` is where that really is.
    let url      : URL
    let folder   : URL
    /// Only to be looked at.
    let isPreview: Bool

    private(set) var phase    : Phase = .opening
    private(set) var file     : ProjectFile?
    private(set) var saveState: EditorSaveState = .saved

    private(set) var language = EditorLanguage(fileNamed: "")

    /// Whether what is typed could be written.
    private(set) var isWritable = true

    /// Why the file is neither followed nor written, until it can be again. Its text stays here meanwhile.
    private(set) var problem: EditorFileProblem?

    /// Lines to choose between, from the first to the last. Nothing is written until there are none.
    private(set) var conflicts: [EditorConflict] = []

    /// What others wrote here lately, from the first to the last.
    private(set) var hunks: [EditorHunk] = []

    @ObservationIgnored
    let storage = NSTextStorage()

    let search = EditorSearch()

    /// Kept for as long as the document, so going to another tab and back finds the caret, the undo and what was in sight
    /// as they were.
    @ObservationIgnored
    private(set) var surface: (any EditorSurface)?

    /// The agent at work in the project, when one is: what comes from outside then is likely its own.
    @ObservationIgnored
    var activeAgent: () -> ModelProvider? = { nil }

    private let files: EditorFileStore

    /// Where to go once there is something to go to.
    @ObservationIgnored
    private var requestedPlace: (line: Int, column: Int?)?

    /// It was given the keyboard before it had anywhere to type.
    @ObservationIgnored
    private var awaitsKeyboard = false

    @ObservationIgnored
    private var baseline: EditorBaseline?

    /// Goes up with every change to the text, whoever made it.
    @ObservationIgnored
    private(set) var revision = 0

    @ObservationIgnored
    private var isApplying = false

    /// Something was typed since it was last told which lines both sides changed.
    @ObservationIgnored
    private var isTyped = false

    /// The file is gone, and to be put back before anything else.
    @ObservationIgnored
    private var isRestoring = false

    @ObservationIgnored
    private var watch: FileWatch?

    @ObservationIgnored
    private var diskCheck: Task<Void, Never>?

    @ObservationIgnored
    private var observer: (any NSObjectProtocol)?

    @ObservationIgnored
    private lazy var saver = SaveScheduler { [weak self] in
        await self?.sync()
    }

    init(
        url      : URL,
        folder   : URL,
        files    : EditorFileStore,
        isPreview: Bool = false
    ) {
        self.url       = url
        self.folder    = folder
        self.files     = files
        self.isPreview = isPreview
        search.document = self
        // The storage tells of every change to it, typed, pasted or made by VoiceOver, as no view does.
        observer = NotificationCenter.default.addObserver(
            forName: NSTextStorage.didProcessEditingNotification,
            object : storage,
            queue  : nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.noteEdit() }
        }
    }

    isolated deinit {
        diskCheck?.cancel()
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    var name: String { file?.name ?? url.lastPathComponent }

    /// Where it is, as far as that is known.
    var path: String { file?.path ?? url.path(percentEncoded: false) }

    /// Something here is not in the file, and might not get there by itself.
    var isUnsaved: Bool { saveState != .saved }

    /// Somebody took the file away.
    var isMissing: Bool { problem == .missing }

    /// Nothing is written until the person does something.
    var isStopped: Bool { problem != nil || !conflicts.isEmpty }

    // MARK: Opening

    /// Reads the file, once, or again if it could not be read.
    func open() async {
        guard phase != .open else { return }

        phase = .opening
        file  = nil
        do {
            let place  = try await files.locate(url, in: folder)
            file       = place
            let disk   = try await files.read(place)
            language   = EditorLanguage(fileNamed: place.name, startingWith: String(disk.text.prefix(256)))
            isWritable = disk.isWritable
            baseline   = EditorBaseline(disk)
            apply([TextEdit(range: NSRange(location: 0, length: storage.length), text: disk.text)])
            phase = .open
            if let requestedPlace { reveal(line: requestedPlace.line, column: requestedPlace.column) }
            await follow()
            // It may have been written while nobody was watching yet.
            await checkDisk()
        } catch {
            phase = .failed(error)
        }
    }

    /// Goes to a line, counted from 1, as soon as the text is on screen.
    func reveal(line: Int, column: Int? = nil) {
        guard phase == .open, let surface else {
            requestedPlace = (line, column)
            return
        }
        requestedPlace = nil
        surface.reveal(line: line, column: column)
    }

    /// Gives the document what it is shown in, the first time it is.
    func attach(_ surface: any EditorSurface) {
        self.surface = surface
        if let requestedPlace { reveal(line: requestedPlace.line, column: requestedPlace.column) }
        if awaitsKeyboard {
            awaitsKeyboard = false
            surface.takeKeyboard()
        }
    }

    /// Whether what is typed goes to the text, or to what searches it.
    var hasKeyboard: Bool { surface?.hasKeyboard == true || search.hasKeyboard }

    /// Has what is typed go here, as soon as the text is on screen.
    func takeKeyboard() {
        awaitsKeyboard = surface == nil
        surface?.takeKeyboard()
    }

    // MARK: What the next step needs to know

    /// Lines others wrote, where they are by now, counted from 0.
    var lastAgentRanges: [Range<Int>] { hunks.map { lines(of: $0.range) } }

    /// Lines to choose between, where they are by now, counted from 0.
    var conflictedRanges: [Range<Int>] { conflicts.map { lines(of: $0.range) } }

    /// The lines that are selected, or the one the caret is in, counted from 0. Nil when nothing shows the text.
    var activeLines: Range<Int>? {
        surface.map { surface in
            let lines = lines(of: surface.selection)
            return lines.lowerBound..<max(lines.upperBound, lines.lowerBound + 1)
        }
    }

    /// The lines some characters are in, counted from 0: none when there are no characters, before the line of that
    /// number.
    func lines(of range: NSRange) -> Range<Int> {
        let first = line(at: range.location)
        guard range.length > 0 else { return first..<first }

        // The break at the end of a line is in that line.
        return first..<(line(at: range.location + range.length - 1) + 1)
    }

    private func line(at offset: Int) -> Int {
        if let line = surface?.line(at: offset) { return line }

        // ponytail: every line from the first is gone through. Only for a text that nothing shows.
        let string = storage.mutableString
        var line   = 0
        var place  = 0
        while place < string.length {
            var end = 0
            string.getLineStart(nil, end: &end, contentsEnd: nil, for: NSRange(location: place, length: 0))
            guard end <= offset else { break }

            line += 1
            place = end
        }
        return line
    }

    // MARK: Saving

    /// Saves without waiting for a pause, and returns once it is done or can not be.
    func save() async {
        await saver.saveNow()
    }

    /// Goes to the lines to choose between after the caret, or to the first ones.
    func revealConflict() {
        let place = surface?.selection.location ?? 0
        guard let next = conflicts.first(where: { $0.range.location > place }) ?? conflicts.first else { return }

        surface?.reveal(next)
    }

    /// Takes one side for lines both changed, or for all of them. What else both sides wrote stays.
    func resolve(
        _ id         : EditorConflict.ID? = nil,
        favoring side: EditorConflict.Side
    ) async {
        // They are what is on screen. Had others changed the lines again since, they are new ones, which nobody has seen.
        let chosen = conflicts.map(\.id).filter { id == nil || $0 == id }
        guard !chosen.isEmpty else { return }

        await save()
        for index in conflicts.indices.reversed() where chosen.contains(conflicts[index].id) { settle(index, for: side) }
        surface?.showConflicts()
        await save()
    }

    private func settle(
        _ index : Int,
        for side: EditorConflict.Side
    ) {
        let conflict = conflicts.remove(at: index)
        let length   = (conflict.external as NSString).length
        baseline?.settle(conflict.baseRange, as: conflict.external)
        for index in index..<conflicts.count { conflicts[index].baseRange.location += length - conflict.baseRange.length }
        // Whatever is told from the text before this is not to be taken any more.
        revision += 1
        guard side == .external else { return }

        apply([TextEdit(range: conflict.range, text: conflict.external)])
        note([
            EditorHunk(
                id       : UUID(),
                provider : conflict.provider,
                range    : NSRange(location: conflict.range.location, length: length),
                before   : conflict.local,
                after    : conflict.external,
                appliedAt: Date()
            ),
        ])
    }

    /// Writes the text where the file was.
    func restore() async {
        isRestoring = true
        await saver.saveNow()
    }

    private func sync() async {
        guard phase == .open, let file else { return }

        // Typing goes on meanwhile, and each time it did it is looked at again. The pause after it brings another turn.
        turns: for _ in 0..<8 {
            guard let baseline else { return }

            let revision = revision
            let local    = storage.snapshot
            // As long as only choices are made, none of the others is told anew: beside lines that are settled it could be
            // taken for another one, and be asked about again.
            if !conflicts.isEmpty, !isTyped, problem == nil, await files.isUntouched(file, since: baseline.stamp), self.revision == revision {
                return
            }
            if saveState != .saved, conflicts.isEmpty { saveState = .saving }
            do {
                if isRestoring {
                    let disk = try await files.restore(
                        file,
                        text       : local,
                        form       : baseline.form,
                        permissions: baseline.stamp.permissions
                    )
                    isRestoring = false
                    settle(disk, isWhole: self.revision == revision)
                } else {
                    switch try await files.sync(file, from: baseline, local: local) {
                    case .same(let disk):
                        settle(disk, isWhole: self.revision == revision)
                    case .merged(let merge, let disk):
                        guard self.revision == revision else { continue }
                        guard !isComposing else { break turns }

                        take(merge)
                        self.baseline = EditorBaseline(merge, with: disk)
                        problem       = nil
                        wait(for: merge.conflicts)
                        // What came together is written the next time around.
                        guard conflicts.isEmpty else {
                            saveState = .edited
                            return
                        }
                        continue
                    }
                }
                if watch == nil || disk(is: baseline) == false { await follow() }
                return
            } catch {
                fail(error)
                return
            }
        }
        // Never quiet for long enough, or in the middle of a word. It is still to be saved.
        saveState = .edited
        saver.noteChange()
    }

    /// The text is not to move under a word that is being composed.
    private var isComposing: Bool { surface?.isComposing == true }

    /// Whether the file is still the one that was there at `old`, and so the one that is watched.
    private func disk(is old: EditorBaseline) -> Bool {
        baseline?.stamp.inode == old.stamp.inode
    }

    /// The file and the text are the same, or were when it was written.
    private func settle(_ disk: DiskText, isWhole: Bool) {
        baseline   = EditorBaseline(disk)
        isWritable = disk.isWritable
        problem    = nil
        wait(for: [])
        saveState  = isWhole ? .saved : .edited
    }

    /// Shows lines to choose between. Those that were there already are the same ones as before.
    private func wait(for found: [LineMerge.Conflict]) {
        isTyped = false
        guard !found.isEmpty || !conflicts.isEmpty else { return }

        var old = conflicts
        conflicts = found.map { conflict in
            guard let index = old.firstIndex(where: { $0.isSame(as: conflict) }) else {
                return EditorConflict(conflict, id: UUID(), provider: activeAgent())
            }

            let known = old.remove(at: index)
            return EditorConflict(conflict, id: known.id, provider: known.provider)
        }
        surface?.showConflicts()
    }

    private func fail(_ problem: EditorFileProblem) {
        isRestoring = false
        if saveState == .saving { saveState = .edited }
        guard problem != .busy else { return saver.noteChange() }

        self.problem = problem
        // Its folder tells when it is back.
        if problem == .missing { Task { await follow() } }
    }

    // MARK: Changes from outside

    private func follow() async {
        guard let file else { return }

        watch = await files.watch(file) { [weak self] in
            Task { @MainActor [weak self] in self?.noteDiskChange() }
        }
    }

    private func noteDiskChange() {
        guard diskCheck == nil else { return }

        // One write is told more than once.
        diskCheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }

            self?.diskCheck = nil
            // Before it is looked at, for nothing to be missed in between: the one there was may be of a file replaced.
            await self?.follow()
            await self?.checkDisk()
        }
    }

    private func checkDisk() async {
        guard let file, let baseline else { return }

        if problem == nil, await files.isUntouched(file, since: baseline.stamp) { return }
        await saver.saveNow()
    }

    /// Puts what others wrote in the text.
    private func take(_ merge: LineMerge) {
        guard !merge.hunks.isEmpty else { return }

        apply(merge.hunks.map { TextEdit(range: $0.localRange, text: $0.after) })
        // The text has to be what was merged to the last character: the next save would take away what is not there.
        if !storage.mutableString.isEqual(to: merge.text) {
            apply([TextEdit(range: NSRange(location: 0, length: storage.length), text: merge.text)])
        }
        let agent = activeAgent()
        let now   = Date()
        note(merge.hunks.map { hunk in
            EditorHunk(
                id       : UUID(),
                provider : agent,
                range    : hunk.mergedRange,
                before   : hunk.before,
                after    : hunk.after,
                appliedAt: now
            )
        })
    }

    private func note(_ new: [EditorHunk]) {
        hunks = Array((hunks + new).suffix(Self.hunkLimit))
    }

    private func apply(_ edits: [TextEdit]) {
        isApplying = true
        defer { isApplying = false }

        if let surface {
            surface.apply(edits)
        } else {
            storage.beginEditing()
            for edit in edits.reversed() { storage.replaceCharacters(in: edit.range, with: edit.text) }
            storage.endEditing()
        }
    }

    // MARK: Typing

    /// Makes edits the person asked for, as one step that can be undone. They are saved as what is typed is.
    func edit(_ edits: [TextEdit]) {
        surface?.apply(edits)
    }

    private func noteEdit() {
        // Colors are attributes, and come at every step of a scroll.
        guard storage.editedMask.contains(.editedCharacters) else { return }

        revision += 1
        move(over: storage.editedRange, by: storage.changeInLength)
        search.follow(over: storage.editedRange, by: storage.changeInLength)
        guard !isApplying else { return }

        isTyped = true
        if saveState != .edited { saveState = .edited }
        saver.noteChange()
    }

    /// Keeps what is known of some lines on them, as the text before them grows or shrinks.
    private func move(over edited: NSRange, by delta: Int) {
        if !hunks.isEmpty {
            for index in hunks.indices { hunks[index].range = hunks[index].range.moved(over: edited, by: delta) }
        }
        if !conflicts.isEmpty {
            for index in conflicts.indices { conflicts[index].range = conflicts[index].range.moved(over: edited, by: delta) }
        }
    }
}
#endif
