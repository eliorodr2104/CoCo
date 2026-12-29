#if os(macOS)
import AppKit
import CodeEditTextView

/// Shows a document with CodeEditTextView, which nothing of CoCo outside this folder knows of.
///
/// It is made once for a document and goes wherever that is shown, so the caret, the undo and what is in sight stay as
/// they were. `frame(of:)` tells where some lines are in `canvas`, for what is to be drawn over them.
@MainActor
final class CodeEditorSurface: EditorSurface {

    /// How much of a text is looked at for the way it is indented.
    private static let sampleLength = 20_000
    /// Over the first line, under the last, and after the longest.
    private static let margin: CGFloat = 8
    /// After the longest where lines are not broken, for the caret to be in sight as what is typed makes it longer.
    private static let reach : CGFloat = 32

    var view: NSView { scroll }

    /// The shortcuts the person chose.
    var shortcuts = ShortcutBindingsStore.defaults

    private let scroll      = NSScrollView()
    private let rows        = EditorRows()
    private let textView   : CodeTextView
    private let numbers    : LineNumbers
    private let cards      : LineCards
    /// The light around what others have just written.
    private let lights     : HunkMarks
    private let highlighter: CodeHighlighter
    private let viewport   : EditorViewport
    private let invisibles = EditorInvisibles()
    private let language   : EditorLanguage
    private let isPreview  : Bool
    /// One step of indentation, as the text has it.
    private var step       : (text: String, width: Int)
    private lazy var marks = SearchMarks(textView)

    private weak var search  : EditorSearch?
    private weak var document: EditorDocument?

    private var style : EditorStyle
    private var accent = NSColor.controlAccentColor
    /// A line to go to once there is a place to show it in.
    private var awaited: (line: Int, column: Int?)?
    /// It was given the keyboard before it was in a window.
    private var awaitsKeyboard = false
    /// The text changed since a key was pressed.
    private var isEdited = false
    /// Something was selected when it was.
    private var wasSelecting = false
    /// How far the next edit may reach. Several at once are made from the last to the first.
    private var limit = 0
    /// What was changed by an edit that is taken back, or done again.
    private var change: NSRange?
    /// The text has a character more at its end, for as long as an edit there takes.
    private var isPadded = false

    private var monitor  : Any?
    private var observers: [any NSObjectProtocol] = []

    init(
        document: EditorDocument,
        style   : EditorStyle,
        grammars: (any EditorGrammarRegistry)?
    ) {
        let language = document.language
        // Code is hard to follow in a narrow place with its lines broken; words are not.
        let wraps    = document.isPreview ? !language.isCode : style.preferences.wrapsLines
        let textView = CodeTextView(
            string              : "",
            font                : style.font,
            lineHeightMultiplier: style.lineHeightMultiple,
            wrapLines           : wraps,
            isEditable          : document.isWritable && !document.isPreview
        )
        self.textView = textView
        self.language = language
        self.style    = style
        viewport    = EditorViewport(textView)
        numbers     = LineNumbers(textView)
        let lights  = HunkMarks(document, under: textView, style: style)
        self.lights = lights
        cards       = LineCards(document, over: textView, in: scroll, style: style) { lights.color(of: $0) }
        highlighter = CodeHighlighter(storage: document.storage, language: language, grammars: grammars)
        isPreview   = document.isPreview
        step        = Self.step(of: document.storage.mutableString, or: style.preferences)
        search      = document.search
        self.document = document

        numbers.bars   = { [weak self] in self?.bars ?? [] }
        numbers.takesComments = { [weak document] in document?.takesComments == true }
        numbers.onComment     = { [weak self] in self?.comment(on: $0) }
        textView.onMenu       = { [weak self] in self?.fill($0, for: $1) }
        rows.tokens    = { [weak self] in self?.highlighter.tokens(in: $0) ?? [] }
        rows.room      = { [weak self] in self?.cards.room(under: $0) ?? 0 }
        rows.onLayout  = { [weak self] in self?.noteLayout() }
        cards.onHeight = { [weak self] in self?.arrange() }
        rows.height    = style.lineHeight
        rows.layout    = textView.layoutManager
        textView.layoutManager.delegate = viewport
        textView.takeGrowth = { [weak rows] in rows?.takeGrowth() ?? 0 }
        textView.typingAttributes = [.font: style.font]
        textView.layoutManager.renderDelegate = rows
        textView.setTextStorage(document.storage)
        textView.delegate         = self
        textView.overscrollAmount = 0

        scroll.documentView          = textView
        scroll.hasVerticalScroller   = true
        scroll.autohidesScrollers    = true
        // The search is at the very top, and the text a little under it.
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: Self.margin, left: 0, bottom: Self.margin, right: 0)
        scroll.addFloatingSubview(numbers, for: .horizontal)
        dress()

        if !isPreview { textView.selectionManager.setSelectedRange(NSRange(location: 0, length: 0)) }
        highlighter.onChange   = { [weak self] in self?.color($0) }
        document.glow.onChange = { [weak self] in self?.view.superview?.needsLayout = true }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseUp]) { [weak self] event in
            MainActor.assumeIsolated { self?.takes(event) == true } ? nil : event
        }
        observe(NSTextStorage.didProcessEditingNotification, of: document.storage) { $0.follow() }
        observe(NSView.frameDidChangeNotification, of: textView) {
            $0.placeNumbers()
            $0.staysInPlace()
        }
        observe(NSView.boundsDidChangeNotification, of: scroll.contentView) { $0.cards.noteSight() }
        observe(NSWindow.didChangeOcclusionStateNotification, of: nil) { $0.cards.noteSight() }
        observe(TextView.textWillChangeNotification, of: textView) { $0.limit = $0.textView.textStorage.length }
        observe(TextSelectionManager.selectionChangedNotification, of: textView.selectionManager) {
            $0.showBrackets()
            $0.numbers.needsDisplay = true
        }
        for name in [Notification.Name.NSUndoManagerWillUndoChange, .NSUndoManagerWillRedoChange] {
            observe(name, of: textView.undoManager) { $0.willTakeBack() }
        }
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            observe(name, of: textView.undoManager) { $0.didTakeBack() }
        }
    }

    isolated deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        observers.forEach(NotificationCenter.default.removeObserver)
        // The system may keep the text view for a while. It goes on hearing of any scroll view that is made at the address of
        // its own, and without one takes all of its lines to be in sight: the next file would wait until they are laid out.
        textView.layoutManager.delegate = nil
    }

    /// What the text is drawn on, as long as the text is.
    var canvas: NSView { textView }

    func show(_ style: EditorStyle, isEditable: Bool) {
        let isEditable = isEditable && !isPreview
        // It lets go of the keyboard at this, whatever it was before.
        if textView.isEditable != isEditable { textView.isEditable = isEditable }
        guard style != self.style else { return }

        let isOtherSize = style.typography != self.style.typography || style.preferences != self.style.preferences
        if style.preferences != self.style.preferences { step = Self.step(of: textView.textStorage.mutableString, or: style.preferences) }
        self.style = style
        keepTop {
            if isOtherSize { rows.widest = 0 }
            dress()
            guard isOtherSize else { return }

            // Only this has it guess again how tall the lines out of sight are.
            textView.layoutManager.renderDelegate = rows
            textView.layoutManager.layoutLines()
        }
        showCards()
    }

    /// Where some lines are in `canvas`, counted from 0. Nil when there are none of them.
    func frame(of lines: Range<Int>) -> CGRect? {
        guard !lines.isEmpty,
              let first = textView.layoutManager.textLineForIndex(lines.lowerBound),
              let last  = textView.layoutManager.textLineForIndex(lines.upperBound - 1) else { return nil }

        return CGRect(x: 0, y: first.yPos, width: textView.bounds.width, height: last.yPos + last.height - first.yPos)
    }

    // MARK: EditorSurface

    var selection: NSRange {
        textView.selectionManager.textSelections.first?.range ?? NSRange(location: 0, length: 0)
    }

    /// Not once the keyboard is elsewhere: the word is not gone on with then.
    var isComposing: Bool {
        textView.hasMarkedText() && view.window?.isKeyWindow == true && view.window?.firstResponder === textView
    }

    func line(at offset: Int) -> Int? {
        textView.layoutManager.textLineForOffset(offset)?.index
    }

    func apply(_ edits: [TextEdit]) {
        guard !edits.isEmpty else { return }

        endWord()
        let selections = selections.map { $0.selectionMoved(over: edits, of: textView.textStorage.mutableString) }
        keepTop(over: edits) {
            // With a caret, each edit would have the text scroll to it.
            textView.selectionManager.setSelectedRanges([])
            replace(edits)
            textView.selectionManager.setSelectedRanges(selections)
        }
    }

    func perform(_ action: ShortcutAction) {
        // The menu has these keys too, which may be pressed while a message is written.
        guard textView.isEditable, view.window?.firstResponder === textView, !isComposing else { return }

        let text = textView.textStorage.mutableString
        let change: LineShift.Change?
        switch action {
        case .toggleComment:
            apply(selectedLines.commented(from: language.commentMarks.open, to: language.commentMarks.close))
            return
        case .duplicateLine:
            change = LineShift(text: text, selections: selections).duplicated(lineBreak: textView.layoutManager.detectedLineEnding.rawValue)
        case .moveLineUp, .moveLineDown:
            change = LineShift(text: text, selections: selections).moved(up: action == .moveLineUp)
        default:
            return
        }
        guard let change else { return }

        apply(change.edits)
        textView.selectionManager.setSelectedRanges(change.selections)
        textView.scrollSelectionToVisible()
    }

    func reveal(line: Int, column: Int?) {
        guard view.window != nil, textView.visibleRect.height > 0 else {
            awaited = (line, column)
            return
        }

        awaited = nil
        let layout = textView.layoutManager!
        guard let place = layout.textLineForIndex(min(max(line, 1), layout.lineCount) - 1) else { return }

        // Its break is not something to select, nor to put the caret behind.
        let text  = textView.textStorage.mutableString
        var end   = 0
        text.getLineStart(nil, end: nil, contentsEnd: &end, for: NSRange(location: place.range.location, length: 0))
        let start = min(place.range.location + max((column ?? 1) - 1, 0), end)
        let whole = NSRange(location: place.range.location, length: end - place.range.location)
        textView.selectionManager.setSelectedRanges([isPreview ? whole : NSRange(location: start, length: 0)])
        scroll(toCharacter: start)
    }

    func select(_ range: NSRange) {
        // For one alone, and with the keyboard elsewhere, the line of the caret would not be drawn again.
        textView.selectionManager.setSelectedRanges([range])
        scroll(toCharacter: range.location)
    }

    func mark(_ places: [NSRange], current: NSRange?) {
        marks.show(places, current: current)
    }

    func showCards() {
        let hadKeyboard = hasKeyboard
        numbers.needsDisplay = true
        cards.update(style)
        keepTop { cards.arrange() }
        // It was on a button that is gone now.
        if hadKeyboard, !hasKeyboard { takeKeyboard() }
    }

    func show(_ range: NSRange) {
        let lines = NSRange(location: LineCards.anchor(of: range), length: 0).union(NSRange(location: range.location, length: 0))
        guard let first = line(at: lines.location), let last = line(at: lines.upperBound), let frame = frame(of: first..<(last + 1)) else { return }

        textView.scrollToVisible(frame)
    }

    var hasKeyboard: Bool {
        (view.window?.firstResponder as? NSView)?.isDescendant(of: view) == true
    }

    func takeKeyboard() {
        awaitsKeyboard = view.window == nil
        view.window?.makeFirstResponder(textView)
    }

    // MARK: Its place on screen

    func arrive() {
        document?.glow.isInSight = true
        if awaitsKeyboard { takeKeyboard() }
    }

    func leave() {
        document?.glow.isInSight = false
        cards.noteSight()
    }

    /// Whether an edge beside it is being pulled.
    var isPulled: Bool {
        get { cards.isPulled }
        set { cards.isPulled = newValue }
    }

    /// The view has a place on screen now, or another one, or its lines have.
    func settle() {
        if let awaited {
            // Its parts have no size before this. Then what is above the line is measured, for the line to be where it is
            // said to be.
            view.layoutSubtreeIfNeeded()
            textView.updateFrameIfNeeded()
            textView.layoutManager.layoutLines()
            reveal(line: awaited.line, column: awaited.column)
        }
        arrange()
    }

    /// Puts what goes with the lines where they are.
    private func arrange() {
        if isWidened { placeNumbers() }
        // Whoever asks for a layout in the middle of one is not heard. To stay in place may bring other lines into sight, and
        // with them other cards.
        for _ in 0..<3 {
            if !cards.isEmpty {
                if cards.isFitting { cards.arrange() } else { showCards() }
            }
            guard staysInPlace() else { break }
        }
        lights.arrange()
    }

    private func noteLayout() {
        numbers.needsDisplay = true
        if !cards.isEmpty || !lights.isEmpty || rows.growth != 0 || isWidened { view.superview?.needsLayout = true }
    }

    /// Has what is in sight not move as the lines above it turn out to be higher than they were taken for. Returns whether
    /// they did.
    @discardableResult
    private func staysInPlace() -> Bool {
        let growth = rows.takeGrowth()
        if growth != 0 { scroll(to: scroll.contentView.bounds.minY + growth) }
        return growth != 0
    }

    // MARK: Keys

    /// Whether an event is for nobody else.
    private func takes(_ event: NSEvent) -> Bool {
        guard let window = view.window, event.window === window else { return false }

        guard event.type == .keyDown else {
            if event.type == .leftMouseDown { meets(event) } else { leaves(event) }
            return false
        }
        // A keyboard of other letters than Latin ones has those while ⌘ is held.
        let typed = [event.charactersIgnoringModifiers, event.characters].compactMap(\.self)
        let key   = (typed.first { $0.allSatisfy(\.isASCII) } ?? "").lowercased()
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let isInText  = window.firstResponder === textView
        // A bracket typed with ⇧ comes as a brace: what the key is without it is what a shortcut has.
        let pressed   = [ShortcutBinding(key: key, modifiers: .init(modifiers)), ShortcutBinding(event: event)].compactMap(\.self)
        if searches(modifiers, key, pressed, isInText: isInText) || batches(modifiers, key) { return true }
        guard isInText, !isComposing else { return false }

        // It goes on selecting from where the caret was before the text changed, or before ← left what was selected.
        let selections  = selections
        let isSelecting = selections.contains { $0.length > 0 }
        if isEdited || wasSelecting && !isSelecting || selections != textView.selectionManager.textSelections.map(\.range) {
            textView.selectionManager.setSelectedRanges(selections)
        }
        isEdited     = false
        wasSelecting = isSelecting
        // One step to undo: what a key does at all the carets, and an accent with its letter, which begins with no character.
        textView._undoManager?.endUndoGrouping()
        if selections.count > 1 || event.characters?.isEmpty == true { textView._undoManager?.beginUndoGrouping() }
        return textView.isEditable && (
            changesLines(modifiers, key, pressed)
                || crossesWords(modifiers, event.specialKey)
                || passesCards(event)
                || helps(with: event.characters ?? "", modifiers)
        )
    }

    /// A click on the text, before the text has it.
    private func meets(_ click: NSEvent) {
        let point  = textView.convert(click.locationInWindow, from: nil)
        let layout = textView.layoutManager!
        guard let place = scroll.superview?.convert(click.locationInWindow, from: nil), scroll.hitTest(place) === textView else { return }

        if textView.hasMarkedText() {
            endWord()
            // The click finds nothing in a line that was not laid out again.
            layout.layoutLines()
        }
        // A word is looked for at the caret, which a click does not move where nothing can be typed.
        if !textView.isEditable, click.clickCount > 1, let place = layout.textOffsetAtPoint(point) {
            textView.selectionManager.setSelectedRanges([NSRange(location: place, length: 0)])
        }
    }

    /// A click elsewhere closes a field with nothing new in it, as it does the card of a quote. The lines under it go up then:
    /// not while the button is held, which would select them, nor before whoever was clicked has heard of it. The first of two
    /// clicks at one place may have opened it.
    private func leaves(_ click: NSEvent) {
        guard click.clickCount < 2, let document, let comments = document.comments,
              let place = scroll.superview?.convert(click.locationInWindow, from: nil) else { return }

        let clicked = scroll.hitTest(place).flatMap(cards.comment(with:))
        for (comment, _) in document.placedComments where comment.isWriting && comment.id != clicked && !cards.isComposing(in: comment.id) {
            Task { if comment.isWriting, !comment.isChanged { comments.cancel(comment) } }
        }
    }

    /// Which of some actions has the keys that were pressed.
    private func action(of pressed: [ShortcutBinding], among actions: [ShortcutAction]) -> ShortcutAction? {
        actions.first { shortcuts[$0].map(pressed.contains) == true }
    }

    private func searches(
        _ modifiers: NSEvent.ModifierFlags,
        _ key      : String,
        _ pressed  : [ShortcutBinding],
        isInText   : Bool
    ) -> Bool {
        guard let search else { return false }

        let action = action(of: pressed, among: [.findInFile, .findNext, .findPrevious])
        guard isInText || search.hasKeyboard || action == .findInFile && takesSearch(search) else { return false }

        switch action {
        case .findInFile:
            search.open()
            return true
        case .findNext where search.isOpen:
            search.next()
            return true
        case .findPrevious where search.isOpen:
            search.previous()
            return true
        default:
            break
        }
        switch (modifiers, key) {
        case ([.command, .option], "f") where search.canReplace:
            search.replaces = true
            search.open()
        case ([], "\u{1b}") where search.isOpen && isInText && !isComposing:
            search.close()
        default:
            return false
        }
        return true
    }

    /// The keyboard is not in the file. The way back to a search that is open is the same from anywhere, and where nothing
    /// has the keyboard the file is what there is to search.
    private func takesSearch(_ search: EditorSearch) -> Bool {
        search.isOpen || !isPreview && document?.file != nil && view.window.map { $0.firstResponder === $0 } == true
    }

    /// The chat has a button with this key, which would be pressed wherever the keyboard is.
    private func batches(_ modifiers: NSEvent.ModifierFlags, _ key: String) -> Bool {
        guard modifiers == .command, key == "\r",
              let comments = document?.comments,
              let view     = view.window?.firstResponder as? NSView,
              let comment  = cards.comment(with: view).flatMap({ comments[$0] }), comment.isWriting else { return false }

        Task { await comments.batch(comment) }
        if !comment.isBlank { document?.leaveComment(isSaid: true) }
        return true
    }

    private func changesLines(_ modifiers: NSEvent.ModifierFlags, _ key: String, _ pressed: [ShortcutBinding]) -> Bool {
        if let action = action(of: pressed, among: [.toggleComment, .duplicateLine, .moveLineUp, .moveLineDown]) {
            perform(action)
            return true
        }
        switch (modifiers, key) {
        case (.command, "]"),
             ([], "\t") where selections.contains { line(at: $0.location) != line(at: $0.upperBound) }:
            apply(selectedLines.movedIn(by: step.text))
        case (.command, "["), (.shift, "\u{19}"):
            apply(selectedLines.movedOut(by: step.width))
        // Above the 7 on many keyboards.
        case ([.command, .shift], "/") where shortcuts[.toggleComment] == ShortcutAction.toggleComment.defaultBinding:
            perform(.toggleComment)
        default:
            return false
        }
        return true
    }

    private func crossesWords(_ modifiers: NSEvent.ModifierFlags, _ key: NSEvent.SpecialKey?) -> Bool {
        guard modifiers == .option, let key, [.leftArrow, .rightArrow, .delete, .deleteForward].contains(key) else { return false }

        let isForward = [.rightArrow, .deleteForward].contains(key)
        let text      = textView.textStorage.mutableString
        let words     = selections.map { text.word(from: isForward ? $0.upperBound : $0.location, isForward: isForward) }
        if [.leftArrow, .rightArrow].contains(key) {
            let carets = words.map { NSRange(location: isForward ? $0.upperBound : $0.location, length: 0) }
            textView.selectionManager.setSelectedRanges(carets)
        } else {
            let gone = zip(selections, words).map { $0.length > 0 ? $0 : $1 }
            apply(gone.merged.map { TextEdit(range: $0, text: "") })
        }
        textView.scrollSelectionToVisible()
        return true
    }

    /// ↑ and ↓ look for the next line half a line away. That is where a card is, and there they would stay.
    private func passesCards(_ event: NSEvent) -> Bool {
        // As they are, and with ⌃ as in any text on the Mac.
        guard !cards.isEmpty, [.upArrow, .downArrow].contains(event.specialKey) || ["\u{10}", "\u{e}"].contains(event.characters) else { return false }

        let place = scroll.contentView.bounds.minY
        cards.fold { textView.keyDown(with: event) }
        scroll(to: place)
        textView.scrollSelectionToVisible()
        return true
    }

    private func helps(with typed: String, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        guard selections.count == 1, modifiers.isDisjoint(with: [.command, .control]) else { return false }

        let aid = TypingAid(
            text               : textView.textStorage.mutableString,
            selection          : selection,
            step               : step.text,
            width              : step.width,
            hasBlocksAfterColon: language.opensBlocksWithColon
        )
        let change = switch typed {
        case "\r", "\u{3}": aid.newLine()
        case "\t" where modifiers.isEmpty: aid.tab()
        case "\u{7f}" where modifiers.isEmpty: aid.backspace()
        // An input method may have another character for it.
        default: language.isCode && textView.inputContext?.selectedKeyboardInputSource?.contains("inputmethod") != true ? aid.bracket(typed) : nil
        }
        guard let change else { return false }

        apply(change.edits)
        textView.selectionManager.setSelectedRanges([change.selection])
        textView.scrollSelectionToVisible()
        return true
    }

    /// Each once, and in the text. It keeps several carets that came to one place, and may have one within an emoji.
    private var selections: [NSRange] {
        let text = textView.textStorage.mutableString
        return textView.selectionManager.textSelections.map { text.whole($0.range) }.merged
    }

    private var selectedLines: LineBlock { LineBlock(selections, in: textView.textStorage.mutableString) }

    // MARK: Lines

    /// Has the person write of a line, or of all that is selected where the line is in that.
    private func comment(on line: NSRange) {
        document?.comment(on: lines(with: line))
    }

    private func lines(with line: NSRange) -> NSRange {
        let selected = textView.textStorage.mutableString.lineRange(for: selection)
        return selection.length > 0 && NSLocationInRange(line.location, selected) ? selected : line
    }

    /// Adds what can be done with the lines under a click: something can be said of them, and what an agent did there taken
    /// back.
    private func fill(_ menu: NSMenu, for click: NSEvent) {
        guard let document, let layout = textView.layoutManager,
              let line = layout.textLineForPosition(max(textView.convert(click.locationInWindow, from: nil).y, 0)) else { return }

        var items: [NSMenuItem] = []
        if document.takesComments {
            let place = lines(with: line.range)
            let lines = document.lines(of: place)
            let words = lines.count > 1 ? "Lines \(lines.lowerBound + 1)-\(lines.upperBound)" : "Line \(lines.lowerBound + 1)"
            items.append(MenuItem("Comment on \(words)…") { [weak document] in document?.comment(on: place) })
        }
        if let hunk = document.hunk(in: line.index..<(line.index + 1)) {
            let who = hunk.provider.map { "\($0.title)’s" } ?? "This"
            items += [
                .separator(),
                MenuItem("Undo \(who) Change") { [weak document] in Task { await document?.undo(hunk.id) } },
                MenuItem("Keep \(who) Change") { [weak document] in document?.keep(hunk.id) },
            ]
        }
        guard !items.isEmpty else { return }

        for item in [.separator()] + items { menu.addItem(item) }
    }

    /// One that knows what to do.
    private final class MenuItem: NSMenuItem {

        private let act: () -> Void

        init(_ title: String, act: @escaping () -> Void) {
            self.act = act
            super.init(title: title, action: #selector(run), keyEquivalent: "")
            target = self
        }

        required init(coder: NSCoder) {
            act = {}
            super.init(coder: coder)
        }

        @objc
        private func run() { act() }
    }

    // MARK: Edits

    private func replace(_ edits: [TextEdit]) {
        // It copies the whole text for each, which took a minute for every comma of a large file.
        let edits = edits.count > 1_000 ? [edits.joined(in: textView.textStorage.mutableString)] : edits
        guard textView.isEditable else {
            // Nobody types here, so there is nothing to undo either.
            let storage = textView.textStorage!
            for edit in edits.reversed() {
                storage.replaceCharacters(in: edit.range, with: NSAttributedString(string: edit.text, attributes: textView.typingAttributes))
            }
            return
        }

        textView._undoManager?.endUndoGrouping()
        textView._undoManager?.beginUndoGrouping()
        for edit in edits.reversed() {
            textView.replaceCharacters(in: edit.range, with: edit.text, skipUpdateSelection: true)
        }
        textView._undoManager?.endUndoGrouping()
    }

    /// Leaves a word that is being composed as it is. The text view would take it away.
    private func endWord() {
        guard textView.hasMarkedText() else { return }

        let word = textView.textStorage.mutableString.substring(with: textView.markedRange())
        textView.insertText(word, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    /// What has a colour goes along with the text, before any of it is laid out again. What is beside the lines follows: they
    /// may be elsewhere now, and have other numbers, with the rows they had.
    private func follow() {
        let storage = textView.textStorage!
        guard storage.editedMask.contains(.editedCharacters) else { return }

        noteLayout()
        highlighter.follow(over: storage.editedRange, by: storage.changeInLength)
    }

    private func observe(_ name: Notification.Name, of object: AnyObject?, _ act: @escaping @MainActor (CodeEditorSurface) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { act(self) }
            }
        })
    }

    /// The text view goes to a caret that is out of sight in the middle of taking an edit back, and fails there: the text is
    /// left half edited, and nobody hears of its edits again.
    private func willTakeBack() {
        change = nil
        textView.selectionManager.setSelectedRanges([])
    }

    /// The text view selects what came back, and after an edit in several places what is at others by now, or nothing. What
    /// was done again it selects as well, for the next letter to take its place.
    private func didTakeBack() {
        guard let change, selections != [change] || textView.undoManager?.isRedoing == true else { return }

        select(NSRange(location: change.upperBound, length: 0))
    }

    // MARK: Looks

    /// Shows for a moment which bracket goes with the one before a caret, as Xcode does.
    private func showBrackets() {
        guard let sight = textView.visibleTextRange else { return }

        let text   = textView.textStorage.mutableString
        let places = textView.selectionManager.textSelections.filter(\.range.isEmpty).compactMap {
            text.bracket(matching: $0.range.location - 1, in: sight)
        }
        textView.emphasisManager?.replaceEmphases(
            places.map { Emphasis(range: NSRange(location: $0, length: 1), flash: true) },
            for: "brackets"
        )
    }

    /// Puts the style on, all of it.
    private func dress() {
        let palette   = style.palette
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops           = []
        paragraph.defaultTabInterval = CGFloat(style.preferences.tabWidth) * (" " as NSString).size(withAttributes: [.font: style.font]).width
        rows.attributes = [.font: style.font, .foregroundColor: NSColor(palette.text), .paragraphStyle: paragraph]
        rows.colors     = palette.syntax.mapValues { NSColor($0) }
        rows.height     = style.lineHeight

        accent = NSColor(palette.caret)
        let selection = textView.selectionManager!
        selection.insertionPointColor         = accent
        selection.selectedLineBackgroundColor = NSColor(palette.currentLine)
        selection.selectionBackgroundColor    = NSColor(palette.selection)
        scroll.backgroundColor = NSColor(palette.ground)
        invisibles.font        = style.font
        invisibles.color       = NSColor(palette.text).withAlphaComponent(0.3)
        textView.layoutManager.invisibleCharacterDelegate = style.preferences.showsInvisibles ? invisibles : nil
        if !isPreview { textView.wrapLines = style.preferences.wrapsLines }
        scroll.hasHorizontalScroller = !textView.wrapLines
        numbers.codeFont       = style.font
        numbers.showsNumbers   = style.preferences.showsLineNumbers
        numbers.ground         = textView.wrapLines ? nil : scroll.backgroundColor
        numbers.currentLine    = NSColor(palette.currentLine)
        numbers.button         = style.glass
        marks.paint(palette)
        lights.paint(style)
        // All in sight is laid out again after this.
        textView.typingAttributes = [.font: style.font]
        textView.lineHeight       = style.lineHeightMultiple
        placeNumbers()
    }

    /// Beside the lines there is something to say of, in the color of whoever wrote them.
    private var bars: [(range: NSRange, color: NSColor)] {
        guard let document else { return [] }

        return document.placedComments.map { ($0.range, accent.withAlphaComponent(EditorCommentCard.barOpacity(of: $0.comment))) }
            + document.conflicts.map { ($0.range, accent) }
            + document.offered.map { ($0.range, lights.color(of: $0.provider)) }
    }

    /// Lays out again what has other colours now. That is only ever a matter of the lines in sight, and those around them.
    private func color(_ range: NSRange) {
        rows.remake()
        for line in textView.madeLines where line.range.location < range.upperBound && range.location < line.range.upperBound {
            line.data.setNeedsLayout()
        }
        // At once: until then they have no rows, and a click there would find nothing.
        textView.layoutManager.layoutLines()
    }

    /// Beside all of the text, with as much room as the last of them needs.
    private func placeNumbers() {
        let width = numbers.width(for: textView.layoutManager.lineCount)
        numbers.frame = CGRect(x: 0, y: -scroll.contentInsets.top, width: width, height: textView.frame.height)
        let insets = HorizontalEdgeInsets(left: width, right: room)
        if textView.textInsets != insets { textView.textInsets = insets }
    }

    /// After the text. Where its lines are not broken that is all the way to the end of the longest, as `EditorViewport` says.
    private var room: CGFloat { textView.wrapLines ? Self.margin : rows.widest.rounded(.up) + Self.reach }

    /// A line turned out to be longer than there is room for.
    private var isWidened: Bool { !textView.wrapLines && rows.widest.rounded(.up) + Self.reach > textView.textInsets.right }

    /// Leaves the line at the top where it is, whatever happens to those above it.
    private func keepTop(over edits: [TextEdit] = [], _ change: () -> Void) {
        staysInPlace()
        let layout = textView.layoutManager!
        let place  = scroll.contentView.bounds.minY
        let top    = layout.textLineForPosition(max(textView.visibleRect.minY, 0))
        let start  = top.map { NSRange(location: $0.range.location, length: 0).selectionMoved(over: edits, of: textView.textStorage.mutableString).location }
        change()
        // It is as high as the text is by now, for that to be the end of the way.
        textView.updateFrameIfNeeded()
        guard let top, let start, let line = layout.textLineForOffset(start) else { return }

        // What the lines above grew by is in this.
        _ = rows.takeGrowth()
        scroll(to: place + line.yPos - top.yPos)
    }

    /// What is beside the text goes along, which the text view does not see to.
    private func scroll(toCharacter place: Int) {
        textView.scrollToRange(NSRange(location: place, length: 0))
        scroll(to: scroll.contentView.bounds.minY)
    }

    /// No further than the text goes.
    private func scroll(to place: CGFloat) {
        let clip = scroll.contentView
        let goal = CGRect(origin: CGPoint(x: clip.bounds.minX, y: place), size: clip.bounds.size)
        clip.scroll(to: clip.constrainBoundsRect(goal).origin)
        scroll.reflectScrolledClipView(clip)
    }

    /// One step of indentation, as the first line that has any does it, or as the person has it where none does.
    private static func step(of text: NSString, or preferences: EditorPreferences) -> (text: String, width: Int) {
        let sample = NSRange(location: 0, length: min(text.length, sampleLength))
        let first  = text.range(of: "(?m)^(\\t| {2,8})(?=[^\\s*])", options: .regularExpression, range: sample)
        guard first.location != NSNotFound else { return (preferences.step, preferences.tabWidth) }

        return text.character(at: first.location) == 0x09
            ? ("\t", preferences.tabWidth)
            : (String(repeating: " ", count: first.length), first.length)
    }
}

extension CodeEditorSurface: TextViewDelegate {

    /// It would end the app over a place that is not in the text, and with two carets in a line take away what is after it.
    func textView(_ textView: TextView, shouldReplaceContentsIn range: NSRange, with string: String) -> Bool {
        range.location >= 0 && range.length >= 0 && range.upperBound <= limit
    }

    /// What it keeps for an edit to be taken back shares its characters with the text, as `NSTextStorage.snapshot` says. Only
    /// where that reaches to the end are they changed there, so for this moment it does not.
    func textView(_ textView: TextView, willReplaceContentsIn range: NSRange, with string: String) {
        isPadded = range.upperBound == textView.textStorage.length
        if isPadded { textView.textStorage.append(NSAttributedString(string: " ")) }
    }

    func textView(_ textView: TextView, didReplaceContentsIn range: NSRange, with string: String) {
        if isPadded { textView.textStorage.deleteCharacters(in: NSRange(location: textView.textStorage.length - 1, length: 1)) }
        let length = (string as NSString).length
        let new    = NSRange(location: range.location, length: length)
        isEdited = true
        limit    = range.location
        change   = change.map { $0.moved(over: new, by: length - range.length).union(new) } ?? new
        // Carets after something that was written over were moved as if that had been nothing. They would be behind the text.
        if length > 0, range.length > 0 {
            for caret in textView.selectionManager.textSelections where caret.range.location > range.upperBound + length {
                caret.range.location -= range.length
            }
        }
    }
}
#endif
