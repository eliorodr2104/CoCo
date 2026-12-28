#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// ConversationComposer binds `ComposerBar`, its strips, and SwiftUI file import to a
/// `ComposerViewModel`, forwarding conversation-level actions to its parent.
struct ConversationComposer: View {

    @Bindable
    var viewModel: ComposerViewModel

    let sendsWithCommandReturn: Bool
    var controls              : ComposerBox.Controls = ComposerBox.Controls()

    let onSend       : () -> Void
    let onStop       : () -> Void
    let onAttach     : ([AttachmentSource]) -> Void
    var onSendNow    : (UUID) -> Void = { _ in }
    var onRevealQuote: (MessageQuote) -> Void = { _ in }
    /// The card where a quote is written, when there is one.
    var quoteCard    : QuoteCardModel?
    /// The changes over the composer, when there is a project to have them.
    var diff         : (card: DiffCardModel, changes: GitChangesViewModel)?
    var onRelease    : (() -> Void)?
    var onSteer      : (() -> Void)?
    var onAddProvider: () -> Void = {}

    /// Optional project/folder chooser state shown in the composer's panel when a chat is empty.
    var projects         : [SidebarProject] = []
    var selectedProjectID: UUID?
    var onSelectProject  : (UUID) -> Void = { _ in }
    var onChooseFolder   : () -> Void = {}

    /// Lifts each sent draft out of the composer as a bubble flying to the transcript, when set.
    var flight: SentBubbleFlight?

    /// Carries pieces of the chat into the composer, when set.
    var pieces: PieceFlight?

    /// Keeps the text field for the next place the chat is shown in, when set.
    var field: ComposerField.Link?

    /// Optional scroll-to-end pill rendered inside the composer's glass container as a droplet.
    var scrollPill      : TranscriptController.ScrollPill?
    var onScrollToBottom: () -> Void = {}

    #if DEBUG
    @Environment(DebugPreviewState.self)
    private var debugPreview: DebugPreviewState?
    #endif

    @State
    private var ownField = ComposerField.Link()

    @State
    private var isFocused = false

    @State
    private var sends = 0

    /// The list of waiting messages is open.
    @State
    private var showsOutgoing = false

    /// The list of quotes is open.
    @State
    private var showsQuotes = false

    /// How far each list has risen over its first row.
    @State
    private var outgoingRise: CGFloat = 0

    @State
    private var quotesRise: CGFloat = 0

    /// How far each strip is out of the box, which its glass follows.
    @State
    private var rise = ComposerRise()

    /// How high the rows above the field are, from the top of the composer's glass to its box. Where they are in the window
    /// is not for the body: it would be made again at each step of a resize.
    @State
    private var shelfHeight: CGFloat = 0

    /// The same rows from the composer's own corner, which stay as they are while its pane moves.
    @State
    private var ownShelf: CGRect = .zero

    private var fieldLink: ComposerField.Link { field ?? ownField }

    private static let space = "composer"

    @State
    private var measuredHeight: CGFloat = 0

    private static let supportedTypes: [UTType] = [
        .image,
        .pdf,
        .plainText,
        .sourceCode,
        .json,
        .yaml,
    ]

    var body: some View {
        // One container for the body, the scroll pill's drop and the flying bubble, so their glass blends.
        ComposerGlassContainer {
            composerBar
                .sendsOnReturn(!sendsWithCommandReturn)
                .queuesWhileAnswering(true)
                .onEscape(escapeAction)
                .popupKeys { viewModel.commandMenu.press($0, choose: write) }
                .focusRequest(viewModel.focusRequest)
                .onFocus { isFocused = $0 }
                .strip {
                    strips
                }
                .boxed(resolvedControls)
                .composerScrollPill(
                    pill        : scrollPill,
                    isSuppressed: viewModel.openPanel != nil || quoteCard?.isOpen == true || diff?.card.isOpen == true,
                    room        : shelfHeight,
                    shoulder    : rise.total,
                    onTap       : onScrollToBottom
                )
                .overlay(alignment: .topLeading) {
                    if let flight {
                        SentBubbleFlightView(flight: flight)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let quoteCard {
                        QuoteCardView(
                            model: quoteCard,
                            shelf: $ownShelf
                        )
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let diff, let pieces {
                        DiffCardView(
                            model  : diff.card,
                            changes: diff.changes,
                            pieces : pieces,
                            shelf  : $ownShelf
                        )
                    }
                }
                .coordinateSpace(.named(Self.space))
        }
        .onChange(of: viewModel.openPanel) {
            if viewModel.openPanel != nil {
                showsOutgoing = false
                showsQuotes   = false
                quoteCard?.cancel()
                diff?.card.cancel()
            } else if quoteCard?.isOpen != true {
                viewModel.requestFocus()
            }
        }
        #if DEBUG
        .onChange(of: debugPreview?.cards) {
            if let samples {
                quoteCard?.open(DebugSamples.quote, from: nil, in: samples) { nil }
            }
        }
        #endif
        // One thing at a time over the conversation.
        .onChange(of: quoteCard?.isOpen) {
            if quoteCard?.isOpen == true {
                diff?.card.cancel()
                viewModel.openPanel = nil
                showsOutgoing       = false
                showsQuotes         = false
            } else if viewModel.openPanel == nil {
                viewModel.requestFocus()
            }
        }
        .onChange(of: diff?.card.isOpen) {
            if diff?.card.isOpen == true {
                quoteCard?.cancel()
                viewModel.openPanel = nil
                showsOutgoing       = false
                showsQuotes         = false
                viewModel.requestFocus()
            }
        }
        .onChange(of: showsOutgoing) {
            showsQuotes = showsQuotes && !showsOutgoing
        }
        .onChange(of: showsQuotes) {
            showsOutgoing = showsOutgoing && !showsQuotes
        }
        .animation(
            ComposerBar.stripAnimation,
            value: shownAttachments
        )
        .environment(pieces)
        .onAppear(perform: connectPieces)
        .onChange(of: pieces?.pointer) { _, point in
            fieldLink.view?.textView.showInsertion(at: pieces?.isOverComposer == true ? point : nil)
        }
        .onChange(of: pieces?.arriving) { _, piece in
            fieldLink.view?.textView.showArriving(piece)
        }
        .composerDock(isFocused: isFocused)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            measuredHeight = height
            reportHeight()
        }
        .fileImporter(
            isPresented            : $viewModel.isFileImporterVisible,
            allowedContentTypes    : Self.supportedTypes,
            allowsMultipleSelection: true
        ) { result in
            handleFileImport(result)
        }
    }

    /// An open list covers the chat for a moment, as a panel does, instead of pushing it up.
    private func reportHeight() {
        viewModel.height = measuredHeight - outgoingRise - quotesRise
    }

    /// Made-up drafts from the Debug menu, in a model of their own that nothing sends or saves.
    private var samples: ComposerViewModel? {
        #if DEBUG
        debugPreview?.composer
        #else
        nil
        #endif
    }

    /// The model whose `strip` shows: the real one, unless it has nothing there and the samples do.
    private func model(where hasStrip: (ComposerViewModel) -> Bool) -> ComposerViewModel {
        guard !hasStrip(viewModel), let samples, hasStrip(samples) else { return viewModel }

        return samples
    }

    private var shownAttachments: [MessageAttachment] {
        viewModel.attachments + (samples?.attachments ?? [])
    }

    /// Lets pieces of the chat into the field, where the person is writing or lets them go.
    private func connectPieces() {
        viewModel.insertPiece = { [fieldLink] piece, point in
            guard let field = fieldLink.view?.textView, field.window != nil else { return false }

            field.insert(piece, at: point)
            return true
        }
        pieces?.placeInField = { [fieldLink] id in
            fieldLink.view?.textView.frame(ofPiece: id)
        }
    }

    private var rim: ComposerRim {
        var rim = ComposerRim(
            isLit   : viewModel.isAnswering,
            isAsking: viewModel.isAwaitingPermission,
            sends   : sends,
            tools   : viewModel.toolsStarted
        )
        #if DEBUG
        if let debugPreview {
            rim.isLit    = rim.isLit || debugPreview.isAnswering
            rim.isAsking = rim.isAsking || debugPreview.isAskingPermission
            rim.sends   += debugPreview.waves
            rim.tools   += debugPreview.tools
        }
        #endif
        return rim
    }

    private var escapeAction: (() -> Void)? {
        if viewModel.isAnswering {
            return onStop
        }
        if viewModel.offeredFailure != nil {
            return viewModel.declineOffer
        }
        // Only what costs nothing to quote again: a note goes with its own button.
        if let quote = viewModel.draftQuotes.last(where: { !$0.isBlock }), quote.note == nil {
            return {
                viewModel.removeQuote(id: quote.id)
            }
        }
        return nil
    }

    private var composerBar: ComposerBar {
        ComposerBar(
            draft      : $viewModel.typedDraft,
            recipient  : viewModel.recipient,
            canAnswer  : viewModel.canAnswer,
            isAnswering: viewModel.isAnswering,
            send       : send,
            stop       : onStop,
            release    : onRelease
        )
        .attaches(
            onAttach,
            count: viewModel.attachments.count
        )
        .attachesFiles {
            viewModel.isFileImporterVisible = true
        }
        .carriesNotes(viewModel.draftQuotes.hasNotes)
        .pieces($viewModel.pieces)
        .steers(onSteer)
        .fieldLink(fieldLink)
    }

    /// Sends the draft, first lifting its text out as a bubble when it goes straight to the
    /// transcript rather than to the queue.
    private func send() {
        if let flight, !viewModel.isAnswering, let field = fieldLink.view {
            flight.lift(from: field)
        }
        sends += 1
        onSend()
    }

    private var resolvedControls: ComposerBox.Controls {
        var merged = controls
        if merged.model == nil {
            merged.model = AnyView(
                HStack(spacing: 4) {
                    if let modes = viewModel.permissionModes {
                        ComposerPermissionMenu(
                            modes    : modes,
                            chosen   : viewModel.modelSelection.permissionMode,
                            isEnabled: !viewModel.isAnswering,
                            isOpen   : $viewModel.isBrowsingPermissions,
                            onPlace  : { viewModel.permissionButtonFrame = $0 }
                        )
                    }
                    ComposerModelMenu(
                        selection       : viewModel.modelSelection,
                        offeredProviders: viewModel.offeredProviders,
                        catalogues      : viewModel.catalogues,
                        isEnabled       : !viewModel.isAnswering,
                        onChoose        : { selection in
                            viewModel.selectModel(selection)
                        },
                        isBrowsing      : $viewModel.isBrowsingModels,
                        onPlace         : { viewModel.modelButtonFrame = $0 }
                    )
                }
            )
        }
        let hasAttachments = !shownAttachments.isEmpty || viewModel.attachmentNotice != nil
        if merged.attachments == nil, hasAttachments {
            merged.attachments = AnyView(
                AttachmentStrip(
                    attachments    : shownAttachments,
                    notice         : viewModel.attachmentNotice,
                    preview        : { attachment in
                        owner(of: attachment).previews[attachment]
                    },
                    onRemove       : { attachment in
                        owner(of: attachment).removeAttachment(attachment)
                    },
                    onDismissNotice: {
                        viewModel.dismissAttachmentNotice()
                    }
                )
            )
        }
        merged.panel      = openPanel
        merged.rise       = rise.total
        merged.rim        = rim
        merged.isTakingIn = viewModel.isTakingInFiles
        merged.steers     = steers
        merged.landings   = quoteCard?.landings ?? 0
        merged.onAttach   = onAttach
        return merged
    }

    private func owner(of attachment: MessageAttachment) -> ComposerViewModel {
        model { $0.attachments.contains(attachment) }
    }

    /// The browser that is open, as content for the composer's own glass.
    private var openPanel: ComposerPanel? {
        guard let id = viewModel.openPanel else { return nil }

        return ComposerPanel(
            id         : id,
            anchor     : anchor(of: id),
            isOnControl: { point in
                [viewModel.modelButtonFrame, viewModel.projectButtonFrame, viewModel.permissionButtonFrame]
                    .contains { $0.contains(point) }
            },
            close      : closePanel,
            content    : { available in
                switch id {
                    case .models:
                        AnyView(modelBrowser(in: available))
                    case .projects:
                        AnyView(projectBrowser(in: available))
                    case .permissions:
                        AnyView(permissionBrowser(in: available))
                    case .commands:
                        AnyView(
                            ComposerCommandPopover(
                                menu     : viewModel.commandMenu,
                                maxWidth : available.width,
                                maxHeight: available.height,
                                choose   : write
                            )
                        )
                }
            }
        )
    }

    private func anchor(of panel: ComposerPanel.ID) -> CGRect {
        switch panel {
            case .models:      viewModel.modelButtonFrame
            case .projects:    viewModel.projectButtonFrame
            case .permissions: viewModel.permissionButtonFrame
            // Over the slash, which begins the draft.
            case .commands:    CGRect(x: viewModel.shelfFrame.minX + 60, y: viewModel.shelfFrame.maxY, width: 0, height: 0)
        }
    }

    /// Puts `command` where its name was begun, as one edit that can be undone. The person sends it.
    private func write(_ command: AgentCommand) {
        let text = "/\(command.name) "
        guard let field = fieldLink.view?.textView, field.window != nil else {
            viewModel.typedDraft = text
            return
        }
        field.insertText(text, replacementRange: NSRange(location: 0, length: (field.string as NSString).length))
    }

    private func closePanel() {
        viewModel.openPanel = nil
    }

    private func modelBrowser(in available: CGSize) -> some View {
        ComposerModelPopover(
            sources      : viewModel.modelBrowserSources,
            maxWidth     : available.width,
            maxHeight    : available.height,
            choose       : { selection, isSettled in
                viewModel.selectModel(selection, closes: isSettled)
            },
            list         : { provider, again in
                viewModel.wantModels(of: provider, again: again)
            },
            openProviders: {
                closePanel()
                onAddProvider()
            },
            addProvider  : {
                closePanel()
                onAddProvider()
            },
            close        : closePanel
        )
    }

    @ViewBuilder
    private func permissionBrowser(in available: CGSize) -> some View {
        if let modes = viewModel.permissionModes {
            ComposerPermissionPopover(
                modes    : modes,
                chosen   : viewModel.modelSelection.permissionMode,
                maxWidth : available.width,
                maxHeight: available.height,
                onChoose : viewModel.selectPermissionMode,
                onClose  : closePanel
            )
        }
    }

    private func projectBrowser(in available: CGSize) -> some View {
        ComposerProjectPopover(
            projects         : projects,
            selectedProjectID: selectedProjectID,
            maxWidth         : available.width,
            maxHeight        : available.height,
            onSelectProject  : onSelectProject,
            onChooseFolder   : onChooseFolder,
            onClose          : closePanel
        )
    }

    private var steers: [ComposerSteerIntake] {
        [viewModel, samples].compactMap { $0?.acceptedSteer }
    }

    /// Passages of messages and comments on files. A failure has a strip of its own, and pieces are among the words.
    nonisolated private static func isInStrip(_ quote: MessageQuote) -> Bool { !quote.isBlock && !quote.isFailure }

    /// Never more than two rows at rest: the next message to leave, and what the draft replies to.
    private var strips: some View {
        let waiting = model { !$0.outgoing.isEmpty }
        let quoted  = model { $0.draftQuotes.contains(where: Self.isInStrip) }
        let isReal  = waiting === viewModel
        let quotes  = (quoteCard?.shownQuotes(in: quoted) ?? quoted.draftQuotes).filter(Self.isInStrip)
        let failing = model { $0.offeredFailure != nil || $0.draftQuotes.contains(where: \.isFailure) }
        let failures = FailureStrip.Contents(failing)

        // From the box up: each strip moves those above it.
        return ComposerTabSlide(value: quotes.isEmpty ? nil : quotes, rise: $rise.quotes) { quotes in
            QuoteStrip(
                quotes   : quotes,
                recipient: viewModel.recipient,
                isBlank  : quoteCard?.isRowBlank == true,
                isOpen   : $showsQuotes,
                onEdit   : { quote, frame in
                    edit(quote, at: frame, in: quoted)
                },
                onReveal : onRevealQuote,
                onRemove : { quote in
                    quoted.removeQuote(id: quote.id)
                }
            )
            .onGeometryChange(for: CGFloat.self) { proxy in
                max(proxy.size.height - ComposerTab.height, 0)
            } action: { rise in
                quotesRise = rise
                reportHeight()
            }
        } above: {
            ComposerTabSlide(value: failures, rise: $rise.failures) { failures in
                FailureStrip(
                    contents: failures,
                    flight  : pieces,
                    onAsk   : failing.takeOffer,
                    onEdit  : { failure, frame in
                        edit(failure, at: frame, in: failing)
                    },
                    onReveal: onRevealQuote,
                    onRemove: { failures.isOffer ? failing.declineOffer() : failing.removeQuote(id: $0.id) }
                )
            } above: {
                ComposerTabSlide(value: waiting.outgoing.isEmpty ? nil : waiting.outgoing, rise: $rise.outgoing) { messages in
                    OutgoingStrip(
                        messages : messages,
                        takenIDs : steers.map(\.message.id),
                        isOpen   : $showsOutgoing,
                        onSendNow: { id in
                            isReal ? onSendNow(id) : sendSample(id, from: waiting)
                        },
                        onDrop   : { id in
                            waiting.dropOutgoing(id: id)
                        },
                        onEdit   : { id in
                            isReal ? viewModel.editOutgoing(id: id) : waiting.dropOutgoing(id: id)
                        },
                        onMove   : { id, place in
                            waiting.moveQueued(id: id, to: place)
                        }
                    )
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        max(proxy.size.height - ComposerTab.height, 0)
                    } action: { rise in
                        outgoingRise = rise
                        reportHeight()
                    }
                } above: {
                    EmptyView()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: {
            viewModel.shelfFrame = $0
            if shelfHeight != $0.height { shelfHeight = $0.height }
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(Self.space))
        } action: {
            ownShelf = $0
        }
    }

    /// Opens the card out of the row at `frame`; going back, it finds the row next to the field.
    private func edit(
        _ quote : MessageQuote,
        at frame: CGRect,
        in model: ComposerViewModel
    ) {
        quoteCard?.open(quote, from: QuoteOrigin(lines: [frame]), in: model) {
            guard model.draftQuotes.contains(where: { $0.id == quote.id }) else { return nil }

            return QuoteOrigin(lines: [
                CGRect(
                    x     : frame.minX,
                    y     : viewModel.shelfFrame.maxY - ComposerTab.height,
                    width : frame.width,
                    height: ComposerTab.height
                ),
            ])
        }
    }

    /// A made-up message goes nowhere: it only leaves the list the way a real one does.
    private func sendSample(
        _ id        : UUID,
        from samples: ComposerViewModel
    ) {
        if samples.takeSteered(id: id) == nil {
            samples.dropOutgoing(id: id)
        }
    }

    private func handleFileImport(_ result: Result<[URL], any Error>) {
        switch result {
            case .success(let urls):
                let sources = urls.map { AttachmentSource.file($0) }
                onAttach(sources)
            case .failure(let error):
                viewModel.attachmentNotice = "Could not attach selected files: \(error.localizedDescription)"
        }
    }
}
#endif
