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
    var onSendQueued : () -> Void = {}
    var onSendSteered: () -> Void = {}
    var onRevealQuote: (UUID) -> Void = { _ in }
    var onRelease    : (() -> Void)?
    var onSteer      : (() -> Void)?
    var onAddProvider: () -> Void = {}

    /// Optional project/folder chooser state shown in the composer popup when a chat is empty.
    var projects         : [SidebarProject] = []
    var selectedProjectID: UUID?
    var onSelectProject  : (UUID) -> Void = { _ in }
    var onChooseFolder   : () -> Void = {}

    /// Lifts each sent draft out of the composer as a bubble flying to the transcript, when set.
    var flight: SentBubbleFlight?

    /// Optional scroll-to-end pill rendered inside the composer's glass container as a droplet.
    var scrollPill      : TranscriptController.ScrollPill?
    var onScrollToBottom: () -> Void = {}

    @State
    private var fieldLink = ComposerField.Link()

    private static let supportedTypes: [UTType] = [
        .image,
        .pdf,
        .plainText,
        .sourceCode,
        .json,
        .yaml,
    ]

    var body: some View {
        composerBar
            .sendsOnReturn(!sendsWithCommandReturn)
            .queuesWhileAnswering(true)
            .onEscape(escapeAction)
            .focusRequest(viewModel.focusRequest)
            .strip {
                strips
            }
            .boxed(resolvedControls)
            .composerScrollPill(
                pill        : scrollPill,
                isSuppressed: viewModel.isBrowsingModels || viewModel.isBrowsingProjects,
                onTap       : onScrollToBottom
            )
            // Inside the popup's glass container, so the flying bubble's glass leaves the composer's.
            .overlay(alignment: .topLeading) {
                if let flight {
                    SentBubbleFlightView(flight: flight)
                }
            }
            .composerPopup(
                isPresented : $viewModel.isBrowsingProjects,
                placement   : .centred(on: viewModel.projectButtonFrame),
                width       : ComposerProjectPopover.width,
                cornerRadius: ComposerProjectPopover.cornerRadius,
                onClose     : {
                    viewModel.requestFocus()
                }
            ) { availableSize in
                ComposerProjectPopover(
                    projects         : projects,
                    selectedProjectID: selectedProjectID,
                    maxWidth         : availableSize.width,
                    maxHeight        : availableSize.height,
                    onSelectProject  : onSelectProject,
                    onChooseFolder   : onChooseFolder,
                    onClose          : {
                        viewModel.isBrowsingProjects = false
                    }
                )
            }
            .composerPopup(
                isPresented : $viewModel.isBrowsingModels,
                placement   : .centred(on: viewModel.modelButtonFrame),
                width       : ComposerModelPopover.width,
                cornerRadius: ComposerModelPopover.cornerRadius,
                onClose     : {
                    viewModel.requestFocus()
                }
            ) { availableSize in
                ComposerModelPopover(
                    sources      : viewModel.modelBrowserSources,
                    maxWidth     : availableSize.width,
                    maxHeight    : availableSize.height,
                    choose       : { selection in
                        viewModel.selectModel(selection)
                    },
                    openProviders: {
                        viewModel.isBrowsingModels = false
                        onAddProvider()
                    },
                    addProvider  : {
                        viewModel.isBrowsingModels = false
                        onAddProvider()
                    },
                    close        : {
                        viewModel.isBrowsingModels = false
                    }
                )
            }
            .animation(
                ComposerBar.stripAnimation,
                value: viewModel.attachments
            )
            .composerDock()
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                viewModel.height = height
            }
            .fileImporter(
                isPresented            : $viewModel.isFileImporterVisible,
                allowedContentTypes    : Self.supportedTypes,
                allowsMultipleSelection: true
            ) { result in
                handleFileImport(result)
            }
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
        let hasAttachments = !viewModel.attachments.isEmpty || viewModel.attachmentNotice != nil
        if merged.attachments == nil, hasAttachments {
            merged.attachments = AnyView(
                AttachmentStrip(
                    attachments    : viewModel.attachments,
                    notice         : viewModel.attachmentNotice,
                    onRemove       : { attachment in
                        viewModel.removeAttachment(attachment)
                    },
                    onDismissNotice: {
                        viewModel.dismissAttachmentNotice()
                    }
                )
            )
        }
        return merged
    }

    private var strips: some View {
        VStack(spacing: 0) {
            ComposerTabSlide(
                value: viewModel.queue.isEmpty ? nil : viewModel.queue.map(\.stripExcerpt)
            ) { items in
                QueueStrip(
                    items      : items,
                    page       : viewModel.shownQueuedIndex,
                    hidesText  : false,
                    onTextFrame: { _ in },
                    onPage     : { page in
                        viewModel.selectQueuedPage(page)
                    },
                    onSendNow  : onSendQueued,
                    onDrop     : {
                        viewModel.dropShownQueued()
                    },
                    onEdit     : {
                        viewModel.editShownQueued()
                    }
                )
            }

            SteerStrip(
                items    : viewModel.waitingSteered.map(\.stripExcerpt),
                page     : viewModel.shownSteeredIndex,
                onPage   : { page in
                    viewModel.selectSteeredPage(page)
                },
                onSendNow: onSendSteered,
                onDrop   : {
                    viewModel.dropShownSteered()
                },
                onEdit   : {
                    viewModel.editShownSteered()
                }
            )

            ComposerTabSlide(value: viewModel.draftQuote) { quote in
                QuoteStrip(
                    title      : quote.isFromPerson
                        ? "Reply"
                        : "Reply to \(viewModel.recipient)",
                    text       : quote.excerpt,
                    hidesText  : false,
                    onTextFrame: { _ in },
                    onRemove   : {
                        viewModel.clearQuote()
                    },
                    onOpen     : {
                        onRevealQuote(quote.messageID)
                    }
                )
            }
        }
        .modifier(ComposerTabStack())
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
