#if os(macOS)
import SwiftUI

/// Asks for a line of the file under it, shows what is in that line, and goes there.
struct GoToLineView: View {

    let document: EditorDocument
    /// The one of the document's that this is for.
    let request : UUID

    @State
    private var words = ""

    /// Nil until they are counted.
    // ponytail: counted once, as it opens. What an agent writes meanwhile is not in the count, and the editor goes no
    // further than its last line. By `revision` if that is ever felt.
    @State
    private var lines: TextLines?

    @FocusState
    private var isFocused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            // A click beside it is only to put it away.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: leave)
                .accessibilityHidden(true)
            SpotlightPalette(
                text      : $words,
                focus     : $isFocused,
                symbolName: "arrow.right.to.line",
                prompt    : "Line or line:column",
                label     : ShortcutAction.goToLine.title,
                hint      : lines.map { SpotlightHint(words: "1–\($0.lineCount)", isWarning: !words.isEmpty && place == nil) },
                extra     : place.flatMap(preview),
                onSubmit  : { _ in go() },
                onDismiss : leave
            )
            .frame(maxWidth: 400)
            .padding(.horizontal, 24)
            .padding(.top, 40)
        }
        .onAppear { isFocused = true }
        // The keyboard went elsewhere, and stays there.
        .onChange(of: isFocused) {
            if !isFocused { close() }
        }
        .task { lines = await Self.lines(of: document.storage.snapshot) }
    }

    /// What is typed, where the file has such a line.
    private var place: LinePlace? {
        LinePlace(words).flatMap { $0.line <= lines?.lineCount ?? .max ? $0 : nil }
    }

    private func preview(of place: LinePlace) -> AnyView? {
        guard let lines else { return nil }

        let code = lines.beginning(of: place.line)
        return AnyView(
            HStack(spacing: 12) {
                Text(verbatim: "\(place.line)")
                    .foregroundStyle(Color(ComposerBox.quietLabel))
                Text(verbatim: code.isEmpty ? "Empty line" : code)
                    .foregroundStyle(code.isEmpty ? AnyShapeStyle(Color(ComposerBox.quietLabel)) : AnyShapeStyle(.primary))
                Spacer(minLength: 0)
            }
            .font(.system(size: 12, design: .monospaced))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
        )
    }

    private func go() {
        guard let place else { return NSSound.beep() }

        document.reveal(line: place.line, column: place.column)
        leave()
    }

    /// Goes, and gives the keyboard back to the text.
    private func leave() {
        close()
        document.takeKeyboard()
    }

    /// It hears late that the keyboard is gone, and may have been asked for again by then.
    private func close() {
        if document.lineRequest == request { document.lineRequest = nil }
    }

    @concurrent
    private nonisolated static func lines(of text: String) async -> TextLines {
        TextLines(text)
    }
}
#endif
