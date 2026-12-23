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
    var onRevealQuote: (UUID) -> Void = { _ in }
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

    /// Optional scroll-to-end pill rendered inside the composer's glass container as a droplet.
    var scrollPill      : TranscriptController.ScrollPill?
    var onScrollToBottom: () -> Void = {}

    #if DEBUG
    @Environment(DebugPreviewState.self)
    private var debugPreview: DebugPreviewState?
    #endif

    @State
    private var fieldLink = ComposerField.Link()

    @State
    private var isFocused = false

    @State
    private var sends = 0

    /// The list of waiting messages is open.
    @State
    private var showsOutgoing = false

    /// How far that list has risen over its first row.
    @State
    private var outgoingRise: CGFloat = 0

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
                .focusRequest(viewModel.focusRequest)
                .onFocus { isFocused = $0 }
                .strip {
                    strips
                }
                .boxed(resolvedControls)
                .composerScrollPill(
                    pill        : scrollPill,
                    isSuppressed: viewModel.openPanel != nil,
                    onTap       : onScrollToBottom
                )
                .overlay(alignment: .topLeading) {
                    if let flight {
                        SentBubbleFlightView(flight: flight)
                    }
                }
        }
        .onChange(of: viewModel.openPanel) {
            if viewModel.openPanel == nil {
                viewModel.requestFocus()
            } else {
                showsOutgoing = false
            }
        }
        .animation(
            ComposerBar.stripAnimation,
            value: shownAttachments
        )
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

    /// The open list covers the chat for a moment, as a panel does, instead of pushing it up.
    private func reportHeight() {
        viewModel.height = measuredHeight - outgoingRise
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
        if viewModel.draftQuote != nil {
            return {
                viewModel.clearQuote()
            }
        }
        return nil
    }

    private var composerBar: ComposerBar {
        ComposerBar(
            draft      : $viewModel.draft,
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
                ComposerModelMenu(
                    selection       : viewModel.modelSelection,
                    offeredProviders: viewModel.offeredProviders,
                    catalogues      : viewModel.catalogues,
                    isEnabled       : !viewModel.isAnswering,
                    onChoose        : { selection in
                        viewModel.selectModel(selection)
                    },
                    isBrowsing      : $viewModel.isBrowsingModels,
                    anchorFrame     : $viewModel.modelButtonFrame
                )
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
        merged.rim        = rim
        merged.isTakingIn = viewModel.isTakingInFiles
        merged.steers     = steers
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
            anchor     : id == .models ? viewModel.modelButtonFrame : viewModel.projectButtonFrame,
            isOnControl: { point in
                viewModel.modelButtonFrame.contains(point) || viewModel.projectButtonFrame.contains(point)
            },
            close      : closePanel,
            content    : { available in
                switch id {
                    case .models:
                        AnyView(modelBrowser(in: available))
                    case .projects:
                        AnyView(projectBrowser(in: available))
                }
            }
        )
    }

    private func closePanel() {
        viewModel.openPanel = nil
    }

    private func modelBrowser(in available: CGSize) -> some View {
        ComposerModelPopover(
            sources      : viewModel.modelBrowserSources,
            maxWidth     : available.width,
            maxHeight    : available.height,
            choose       : { selection in
                viewModel.selectModel(selection)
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

    /// Never more than two rows at rest: the next message to leave, and what the draft replies to.
    private var strips: some View {
        let waiting = model { !$0.outgoing.isEmpty }
        let quoted  = model { $0.draftQuote != nil }
        let isReal  = waiting === viewModel

        return VStack(spacing: 0) {
            ComposerTabSlide(value: waiting.outgoing.isEmpty ? nil : waiting.outgoing) { messages in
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
            }

            ComposerTabSlide(value: quoted.draftQuote) { quote in
                QuoteStrip(
                    title   : quote.isFromPerson
                        ? "Reply"
                        : "Reply to \(viewModel.recipient)",
                    text    : quote.excerpt,
                    onRemove: {
                        quoted.clearQuote()
                    },
                    onOpen  : {
                        onRevealQuote(quote.messageID)
                    }
                )
            }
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
