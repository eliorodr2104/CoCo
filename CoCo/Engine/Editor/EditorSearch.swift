#if os(macOS)
import Foundation
import Observation

/// The search in an open file: the words, the places they are in, and which of those the person is at.
///
/// The text goes on changing meanwhile, by the person and by agents. A place stays on its words then, and all of them are
/// looked for again.
@Observable
@MainActor
final class EditorSearch {

    private(set) var isOpen = false

    var query = TextQuery() {
        didSet {
            guard query != oldValue else { return }

            last?.note(query)

            // Other words, and not just more or fewer of them: what is marked for the last ones goes, and theirs arrive.
            if !query.words.hasPrefix(oldValue.words), !oldValue.words.hasPrefix(query.words) {
                document?.surface?.mark([], current: nil)
            }
            look(isNew: true)
        }
    }

    /// Whether other words are to take their place, and which.
    var replaces    = false
    var replacement = ""

    /// From the first to the last.
    private(set) var places      : [NSRange] = []
    /// Which of them the person is at.
    private(set) var current     : Int?
    private(set) var isLooking    = false
    /// The words are no pattern that can be read.
    private(set) var isUnreadable = false

    /// What is typed is to go to the search, as soon as that is on screen.
    @ObservationIgnored
    var wantsKeyboard = false

    /// Has it go there at once, where the search is on screen already.
    @ObservationIgnored
    var takeKeyboard: () -> Void = {}

    /// Whether it does.
    @ObservationIgnored
    var hasKeyboard = false {
        didSet { if !hasKeyboard { last?.save() } }
    }

    /// Whether it goes to the words themselves, and not to those that take their place.
    @ObservationIgnored
    var isInWords = false {
        didSet { hasKeyboard = isInWords }
    }

    /// What was looked for last in the project, whichever file it was in.
    @ObservationIgnored
    var last: LastSearch?

    @ObservationIgnored
    weak var document: EditorDocument?

    @ObservationIgnored
    private var task: Task<Void, Never>?

    isolated deinit { task?.cancel() }

    var canReplace: Bool { document.map { $0.isWritable && !$0.isPreview } == true }

    /// Opens with the words that were looked for last in the project, all of them selected. One that is open keeps its own.
    func open() {
        if !isOpen, let last { query = last.query }
        isOpen = true
        goToWords()
        look(isNew: true)
    }

    func goToWords() {
        wantsKeyboard = true
        takeKeyboard()
    }

    /// Goes, and leaves the person at the last place in the text.
    func close() {
        task?.cancel()
        isOpen    = false
        isLooking = false
        places    = []
        go(to: nil)
        document?.takeKeyboard()
        last?.save()
    }

    // MARK: Going from place to place

    /// Goes to the first place after the one the caret is at, and from the last to the first.
    func next() {
        guard !places.isEmpty, let caret = document?.surface?.selection else { return }

        go(to: places.firstIndex { $0.location > caret.location || $0.location == caret.location && $0 != caret } ?? 0)
    }

    func previous() {
        guard !places.isEmpty, let caret = document?.surface?.selection else { return }

        go(to: places.lastIndex { $0.location < caret.location } ?? places.count - 1)
    }

    private func go(to index: Int?) {
        current = index
        if let index { document?.surface?.select(places[index]) }
        mark()
    }

    private func mark() {
        document?.surface?.mark(places, current: current.map { places[$0] })
    }

    // MARK: Looking

    /// The text changed, by whoever it was.
    func follow(over edited: NSRange, by delta: Int) {
        guard isOpen else { return }

        places = places.map { $0.moved(over: edited, by: delta) }
        look(isNew: false)
    }

    /// Looks for the words. The person is taken to the first after the caret when they are new ones, and is left alone when
    /// only the text is.
    private func look(isNew: Bool) {
        task?.cancel()
        guard isOpen else { return }

        // New words are new until they are found, whatever is typed in the text meanwhile.
        let isNew = isNew || isLooking
        isLooking = isNew
        task = Task { [weak self] in
            if !isNew {
                // The text has its lines by now. While it is typed in, only the places it has are shown.
                self?.mark()
                try? await Task.sleep(for: .milliseconds(100))
            }
            // Nothing is kept here that a pattern without end would keep with it.
            guard !Task.isCancelled, let query = self?.query, let text = self?.document?.storage.snapshot else { return }

            let found = await query.places(in: text)
            guard !Task.isCancelled else { return }

            self?.take(found, isNew: isNew)
        }
    }

    private func take(_ found: [NSRange]?, isNew: Bool) {
        isLooking    = false
        isUnreadable = found == nil
        places       = found ?? []
        let caret    = document?.surface?.selection ?? NSRange()
        if isNew {
            go(to: places.isEmpty ? nil : places.firstIndex { $0.location >= caret.location } ?? 0)
        } else {
            current = places.firstIndex(of: caret)
            mark()
        }
    }

    // MARK: Replacing

    /// Puts the other words in the place the person is at, and goes to the next.
    func replace() {
        guard canReplace, let document else { return }
        guard let current else { return next() }

        // Its words may have changed since they were found.
        guard let edit = query.edit(at: places[current], in: document.storage.snapshot, putting: replacement) else {
            return look(isNew: true)
        }

        document.edit([edit])
        places.remove(at: current)
        go(to: places.isEmpty ? nil : current % places.count)
    }

    /// Puts the other words in every place, as one step that can be undone.
    func replaceAll() async {
        guard canReplace, let document else { return }

        while isOpen {
            let revision = document.revision
            let edits    = await query.edits(in: document.storage.snapshot, putting: replacement)
            // What was typed meanwhile is not to be written over.
            guard document.revision == revision else { continue }
            guard !edits.isEmpty else { return }

            // They all go, and would only have to be moved with each edit.
            places  = []
            current = nil
            document.edit(edits)
            return
        }
    }
}
#endif
