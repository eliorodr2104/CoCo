#if os(macOS)
import AppKit

/// What the person says about the lines: that they were looked at, hunk by hunk, and notes under some of them. It is
/// all kept by `changes`.
extension DiffTextView {

    /// Under this a word at the end of a line would take the place of what the line says.
    private static let roomForWords: CGFloat = 380

    /// Shows how the review stands. Called again when it changes, and after other lines are shown.
    func show(reviewed: Set<Int>, notes: [DiffNote]) {
        guard let document else { return }

        for hunk in document.hunks.indices where reviewed.contains(hunk) != self.reviewed.contains(hunk) {
            quiet(document.range(of: document.hunks[hunk]), reviewed.contains(hunk))
        }
        if reviewed != self.reviewed { needsDisplay = true }
        self.reviewed = reviewed

        let known = Set(notes.map(\.id))
        for (id, view) in noteViews where !known.contains(id) {
            let hadKeyboard = window?.firstResponder === view.text
            noteViews[id]   = nil
            view.removeFromSuperview()
            if hadKeyboard { window?.makeFirstResponder(self) }
        }
        noteLines = [:]
        for note in notes {
            guard let line = note.line(in: document) else { continue }

            // ponytail: two that lost their lines to the same one stand over each other's place; the first is shown.
            if noteLines[line] == nil { noteLines[line] = note.id }
            view(of: note).show(note)
        }
        for (id, view) in noteViews { view.isHidden = !noteLines.values.contains(id) }
        fitNotes()
        if let id = noteToWrite, let view = noteViews[id], !view.isHidden {
            noteToWrite = nil
            window?.makeFirstResponder(view.text)
            view.text.setSelectedRange(NSRange(location: (view.text.string as NSString).length, length: 0))
            scrollToVisible(view.frame.insetBy(dx: 0, dy: -DiffTextView.lineHeight))
        }
    }

    /// Lines already reviewed step back: they lose their colours, and are as easy to read.
    private func quiet(_ range: NSRange, _ isQuiet: Bool) {
        if isQuiet {
            layoutManager?.addTemporaryAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, forCharacterRange: range)
        } else {
            layoutManager?.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        }
    }

    private func view(of note: DiffNote) -> DiffNoteView {
        if let view = noteViews[note.id] { return view }

        let view = DiffNoteView(frame: .zero)
        let id   = note.id
        view.accent   = accent
        view.onWrite  = { [weak self] words in
            self?.changes?.write(words, in: id)
            self?.fitNotes()
        }
        view.onRemove = { [weak self] in self?.changes?.removeNote(id) }
        noteViews[id] = view
        addSubview(view)
        return view
    }

    // MARK: Places

    private var noteWidth: CGFloat { max(80, bounds.width - gutter - Self.margin) }

    /// Makes room for each note under its line, as much as its words take.
    func fitNotes() {
        guard let document, let textStorage else { return }

        var heights: [Int: CGFloat] = [:]
        for (line, id) in noteLines { heights[line] = noteViews[id]?.height(forWidth: noteWidth) }
        for line in Set(heights.keys).union(noteHeights.keys) where heights[line] != noteHeights[line] {
            guard document.lines.indices.contains(line) else { continue }

            let range = document.lines[line].range
            let whole = NSRange(location: range.location, length: range.length + 1)
            guard let style = textStorage.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle,
                  let roomy = style.mutableCopy() as? NSMutableParagraphStyle else { continue }

            roomy.paragraphSpacing = heights[line] ?? 0
            textStorage.addAttribute(.paragraphStyle, value: roomy, range: whole)
        }
        if heights != noteHeights {
            noteHeights  = heights
            needsDisplay = true
        }
        placeReview()
    }

    /// At every step of a scroll. The pill goes along with it, and the review stays under its lines: it is placed again
    /// only for other lines. Whatever else moves it calls `placeReview` itself.
    func followScroll() {
        placePill()
        // First: finding the lines may lay out some that move the others.
        let sight = sight
        if awaitsPlacing || sight != placed { placeReview() }
    }

    private var sight: Sight {
        guard let first = line(at: visibleRect.origin), let last = line(at: CGPoint(x: 0, y: visibleRect.maxY)), first <= last
        else { return Sight(lines: nil, hasToggles: hasToggles) }

        return Sight(lines: first ... last, hasToggles: hasToggles)
    }

    /// Puts the notes, and the buttons of the hunks in sight, where their lines are by now.
    func placeReview() {
        for (line, id) in noteLines {
            guard let view = noteViews[id], let frame = frame(ofLine: line) else { continue }

            view.frame = CGRect(x: gutter, y: frame.maxY, width: noteWidth, height: noteHeights[line] ?? 0)
        }
        placeToggles()
    }

    private func placeToggles() {
        var shown = Set<Int>()
        let sight = sight
        placed    = sight
        if let document, sight.hasToggles, let lines = sight.lines {
            for (index, hunk) in document.hunks.enumerated() where lines.contains(hunk.lowerBound - 1) {
                guard let frame = frame(ofLine: hunk.lowerBound - 1) else { continue }

                let toggle = toggles[index] ?? makeToggle(for: index)
                let first  = document.lines[hunk].first { $0.number != nil }?.number
                let last   = document.lines[hunk].last { $0.number != nil }?.number
                toggle.show(
                    isReviewed: reviewed.contains(index),
                    showsWord : bounds.width >= Self.roomForWords,
                    accent    : accent,
                    place     : first.map { "lines \($0) to \(last ?? $0)" } ?? "hunk \(index + 1)"
                )
                toggle.setFrameOrigin(CGPoint(x: bounds.width - Self.margin - toggle.frame.width, y: frame.midY - toggle.frame.height / 2))
                shown.insert(index)
            }
        }
        for (index, toggle) in toggles where !shown.contains(index) {
            toggle.removeFromSuperview()
            toggles[index] = nil
        }
    }

    private func makeToggle(for hunk: Int) -> HunkToggle {
        let toggle    = HunkToggle(frame: .zero)
        toggle.tag    = hunk
        toggle.target = self
        toggle.action = #selector(toggleHunk)
        toggles[hunk] = toggle
        addSubview(toggle)
        return toggle
    }

    private var hasToggles: Bool {
        guard let document, document.hunks.count > 1 else { return false }

        return changes?.selected.map { changes?.canReview($0) == true } ?? true
    }

    /// The room the button at the end of a hunk's line takes from its words.
    var toggleRoom: CGFloat {
        guard hasToggles else { return 0 }

        return (bounds.width >= Self.roomForWords ? 76 : 22) + HunkToggle.gap
    }

    @objc private func toggleHunk(_ sender: HunkToggle) {
        changes?.toggleReviewed(hunk: sender.tag)
    }

    // MARK: Writing

    /// The lines a note begun now would be about: the selected ones, or the one under the pointer.
    var linesToNote: Range<Int>? {
        selectedLines ?? hoveredLine.map { $0 ..< $0 + 1 }
    }

    @objc func writeNote() {
        guard let lines = linesToNote, let id = changes?.note(on: lines) else { return }

        noteToWrite = id
        setSelectedRange(NSRange(location: selectedRange().location, length: 0))
        placePill()
        // One that is there already changes nothing, so nobody would call.
        if let view = noteViews[id] {
            noteToWrite = nil
            window?.makeFirstResponder(view.text)
        }
    }
}

extension DiffTextView: NSLayoutManagerDelegate {

    /// Lines laid out later than those after them move them, and what stands beside them.
    func layoutManager(_ layoutManager: NSLayoutManager, didCompleteLayoutFor textContainer: NSTextContainer?, atEnd layoutFinishedFlag: Bool) {
        guard !noteLines.isEmpty || !toggles.isEmpty, !awaitsPlacing else { return }

        awaitsPlacing = true
        Task { [weak self] in
            self?.awaitsPlacing = false
            self?.placeReview()
        }
    }
}
#endif
