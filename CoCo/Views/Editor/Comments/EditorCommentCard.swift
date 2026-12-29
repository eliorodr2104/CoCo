#if os(macOS)
import SwiftUI

/// What the person says of the lines above, while it is written and after, with what the agent answers.
///
/// The person's words are on a ground of their own, as what is quoted is on the card of a quote. The agent's are under that,
/// on the card itself. It is as high as all of it takes, and says so each time it changes: `onHeight` has the text make room.
struct EditorCommentCard: View {

    /// Between the person's words, the line of what became of them, and the answer.
    static let spacing: CGFloat = 10

    /// From the card to the ground of the person's words, which begins where the text does.
    private static let margin   : CGFloat = 8
    /// From there to the words themselves. All that is under them begins where they do.
    private static let padding  : CGFloat = 12
    private static let trailing : CGFloat = 16
    /// A line of words any longer is hard to follow back to the next one.
    private static let maxWidth : CGFloat = 600
    private static let noteLines = 6
    private static let radius    = CoCoRadii.card

    let comment : CodeComment
    let comments: CodeComments
    let style   : EditorStyle
    /// Of the box, short of what is beside it.
    let boxWidth: CGFloat
    /// Where the text begins beside it.
    let inset   : CGFloat
    /// Whether an edge that gives it another width is being pulled.
    var isPulled = false
    /// The keyboard is to go back to the text: as it was, or once something was said of what is selected there.
    let onLeave : (_ isSaid: Bool) -> Void
    let onHeight: (CGFloat) -> Void

    @State
    private var focusRequest = 0

    @State
    private var isShown = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// How wide the box is over a text as wide as this.
    static func boxWidth(
        in width: CGFloat,
        inset   : CGFloat
    ) -> CGFloat {
        max(min(width - inset + margin - trailing, maxWidth), 160)
    }

    /// Whether to show that the agent is at it with something that moves.
    private var isMoving: Bool { comment.isAnswering && comment.isInSight && !reducesMotion }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            if comment.isWriting { field } else { said }
        }
        .padding(Self.margin)
        .frame(width: boxWidth, alignment: .leading)
        .background { ground }
        .overlay { CoCoRadii.shape(Self.radius).strokeBorder(.primary.opacity(0.08)) }
        .modifier(PaperPeel(progress: isShown || reducesMotion ? 1 : 0))
        // With its shadow, which would be seen through it otherwise. It is there long before it lies flat.
        .animation(.easeOut(duration: 0.1)) { $0.opacity(isShown || reducesMotion ? 1 : 0) }
        .padding(.leading, inset - Self.margin)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
        .frame(maxWidth: .infinity, alignment: .leading)
        // It has the room it had until the text made that anew.
        .frame(maxHeight: .infinity, alignment: .top)
        .background(alignment: .leading) {
            Color(style.theme.accentColorName).opacity(Self.barOpacity(of: comment))
                .frame(width: LineNumbers.barWidth)
                .padding(.leading, LineNumbers.barPlace)
        }
        // The line of the caret is as high as the room is.
        .background(Color(style.theme.groundColorName))
        .tint(Color(style.theme.accentColorName))
        .environment(\.cocoTheme, style.theme)
        .environment(\.colorScheme, style.appearance)
        .onAppear {
            withAnimation(reducesMotion ? nil : PaperPeel.motion) { isShown = true }
        }
        .onChange(of: comment.stage) { _, stage in
            guard stage == .answered else { return }

            AccessibilityNotification.Announcement("\(Self.words(for: comment)), on \(comment.anchor.words)").post()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Comment on \(comment.anchor.words)")
    }

    /// Of the bar beside the lines it is on, and beside itself. Not as clear once those are other ones.
    static func barOpacity(of comment: CodeComment) -> Double { comment.anchor.isOutdated ? 0.35 : 1 }

    private var ground: some View {
        ZStack {
            CoCoRadii.shape(Self.radius).fill(Color(style.theme.surfaceColorName))
            if isMoving {
                CommentHalo(radius: Self.radius)
                    .padding(-CommentHalo.reach)
                    .transition(.opacity)
            }
        }
        // It goes out softly with the answer, and at once where nobody sees it.
        .animation(.easeOut(duration: 0.3), value: comment.isAnswering)
    }

    /// Has the person's own words on the ground that is theirs.
    private func own(_ words: some View) -> some View {
        words
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Self.padding)
            .background(
                QuoteCardContent.secondGround,
                in: CoCoRadii.shape(CoCoRadii.concentric(outer: Self.radius, padding: Self.margin))
            )
    }

    /// The one line under them: what there is to know on the left, and to do on the right.
    private func line(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 6) { content() }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(.primary)
            .frame(minHeight: 24)
            .padding(.leading, Self.padding)
    }

    private func prominent(_ title: String, isEnabled: Bool = true, action: @escaping () -> Void) -> some View {
        let colors = style.button
        return Button(action: action) {
            Text(title).foregroundStyle(Color(colors.ink).opacity(isEnabled ? 1 : 0.6))
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(colors.fill))
        .disabled(!isEnabled)
    }

    // MARK: Writing

    @ViewBuilder
    private var field: some View {
        @Bindable
        var comment = comment

        own(
            ComposerField(
                text        : $comment.words,
                placeholder : "Comment on \(comment.anchor.words)…",
                onSubmit    : comment.stage == .new ? send : batch,
                onEscape    : cancel,
                focusRequest: focusRequest,
                maximumLines: 5
            )
            // It has some room of its own over and under its lines.
            .padding(.vertical, 6)
        )
        .onChange(of: comment.focusRequest, initial: true) { focusRequest += 1 }

        line {
            if comment.anchor.isOutdated { outdated }
            Spacer(minLength: 0)
            Button("Cancel", action: cancel)
                .help("Close without saving it (Esc)")
            if comment.stage == .new {
                Button("Add to Batch", action: batch)
                    .disabled(comment.isBlank)
                    .help("Keep it for your next message, with what else you say of the code (⌘↩)")
                prominent("Send", isEnabled: !comment.isBlank, action: send)
                    .help("Send it now, or as soon as the agent is done (↩). Use ⇧↩ for a new line.")
            } else {
                prominent("Save", isEnabled: !comment.isBlank, action: batch)
                    .help("Save it in your next message (↩). Use ⇧↩ for a new line.")
            }
        }
    }

    private func send() {
        guard !comment.isBlank else { return }

        Task { await comments.send(comment) }
        onLeave(true)
    }

    private func batch() {
        guard !comment.isBlank else { return }

        Task { await comments.batch(comment) }
        onLeave(true)
    }

    private func cancel() {
        onLeave(false)
        comments.cancel(comment)
    }

    // MARK: Said

    @ViewBuilder
    private var said: some View {
        if let note = comment.note {
            own(
                Text(note)
                    .font(.system(size: 13))
                    .lineLimit(Self.noteLines)
                    .help(note)
                    .padding(.vertical, 10)
            )
        }
        line {
            state
            if comment.anchor.isOutdated { outdated }
            Spacer(minLength: 0)
            buttons.fixedSize()
        }
        if let reply = comment.reply {
            CommentReplyView(
                text     : reply,
                width    : boxWidth - 2 * (Self.margin + Self.padding),
                style    : TranscriptStyle(
                    bodyPointSize : 13,
                    codeFontFamily: style.typography.family,
                    usesLigatures : style.typography.usesLigatures,
                    theme         : style.theme
                ),
                isGrowing: comment.isAnswering,
                isPulled : isPulled,
                onOpen   : comments.onOpenLink
            )
            .padding(.horizontal, Self.padding)
            .padding(.bottom, Self.padding - Self.margin)
        }
    }

    private var state: some View {
        HStack(spacing: 6) {
            Group {
                if let provider = comment.provider {
                    ProviderIcon(provider: provider, size: 13, showsBadge: false)
                } else {
                    Image(systemName: comment.stage == .waiting ? "clock" : "tray")
                        .font(.system(size: 11, weight: .medium))
                }
            }
            // The words stay where they are as one takes the place of another.
            .frame(width: 15)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                // All of them or none: the rest of the line says enough where there is no room.
                ViewThatFits(in: .horizontal) {
                    Text(Self.words(for: comment))
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Color.clear.frame(width: 0, height: 0)
                }
                if comment.isAnswering {
                    CommentDots(moves: isMoving)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
                }
            }
        }
        .foregroundStyle(Color(ComposerBox.quietLabel))
        .help(Self.words(for: comment))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.words(for: comment))
    }

    private var outdated: some View {
        StatusPill(title: "Outdated")
            .help("These lines were changed or deleted since")
    }

    @ViewBuilder
    private var buttons: some View {
        switch comment.stage {
        case .batched:
            let count = comments.batched.count
            GlyphButton(symbol: "pencil", label: "Edit comment", help: "Change what you say of these lines") { comments.edit(comment) }
            trash("Delete comment", help: "Delete it. It was not sent.")
            prominent(count > 1 ? "Send All \(count)" : "Send Now", action: comments.onSendBatch)
                .help(count > 1 ? "Send your \(count) comments in one message" : "Send it by itself, without what else is in your message")
        case .new, .waiting:
            EmptyView()
        case .asked, .answered, .stopped, .failed:
            GlyphButton(symbol: "bubble.left", label: "Show in Chat", help: "Show in Chat") { comments.onShow(comment) }
            trash("Delete comment from the editor", help: "Delete it here. It stays in the chat.")
        }
    }

    private func trash(_ label: String, help: String) -> some View {
        GlyphButton(symbol: "trash", label: label, help: help) { comments.remove(comment) }
    }

    /// What became of it, in a few words.
    static func words(for comment: CodeComment) -> String {
        let who = comment.provider?.title ?? "The agent"
        return switch comment.stage {
        case .new, .batched: "In your next message"
        case .waiting      : "Goes once the agent is done"
        case .asked        : comment.reply == nil ? "\(who) is on it" : "\(who) is answering"
        case .answered     : comment.reply == nil ? "\(who) answered in the chat" : "\(who) answered"
        case .stopped      : "\(who) was stopped"
        case .failed       : "\(who) could not answer"
        }
    }
}
#endif
