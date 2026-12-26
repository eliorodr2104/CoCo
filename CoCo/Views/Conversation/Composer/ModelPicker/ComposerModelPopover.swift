#if os(macOS)
import SwiftUI

/// ComposerModelPopover renders the Liquid Glass model and provider browser anchored above the composer.
struct ComposerModelPopover: View {

    static let width : CGFloat = 460
    static let height: CGFloat = 360
    static let cornerRadius: CGFloat = CoCoRadii.sheet

    /// Posted before Settings is opened from here, for whoever owns it to show the providers in it.
    nonisolated static let providersRequested = Notification.Name("coco.composer.providersRequested")

    private static let railWidth: CGFloat = 52
    private static let bandHeight: CGFloat = 56
    /// The line under the search field that tells the model of the chat from the next one.
    private static let changeHeight: CGFloat = 20
    private static let scaffoldBleed: CGFloat = 24

    /// Height over which a list's bottom edge fades while more of it lies below.
    private static let scrollFadeHeight: CGFloat = 36

    /// Room left under the last row of a column once it is scrolled to its end.
    static let listBottomInset: CGFloat = 24

    let sources      : ComposerModelBrowser.Sources
    let maxWidth     : CGFloat
    let maxHeight    : CGFloat
    /// Told what is chosen, and whether that settles it, or there is an effort left to choose.
    let choose       : (ModelSelection, _ isSettled: Bool) -> Void
    /// Asks a provider for its models, once unless `again`.
    let list         : (ModelProvider, _ again: Bool) -> Void
    let openProviders: () -> Void
    let addProvider  : () -> Void
    let close        : () -> Void

    @State
    private var browser: ComposerModelBrowser

    @State
    private var isLoaded: Bool = false

    @State
    private var showsSkeleton: Bool = false

    @FocusState
    private var isSearchFocused: Bool

    @State
    private var hoveredProvider: ModelProvider?

    @State
    private var isAddHovered: Bool = false

    @State
    private var listWidth: CGFloat = 0

    /// The model row under the pointer, which moves the list's highlight without scrolling it.
    @State
    private var hoveredRow: Int?

    @State
    private var railHasMore: Bool = false

    @State
    private var listHasMore: Bool = false

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.openSettings)
    private var openSettings

    init(
        sources      : ComposerModelBrowser.Sources,
        maxWidth     : CGFloat = ComposerModelPopover.width,
        maxHeight    : CGFloat,
        choose       : @escaping (ModelSelection, _ isSettled: Bool) -> Void,
        list         : @escaping (ModelProvider, _ again: Bool) -> Void = { _, _ in },
        openProviders: @escaping () -> Void = {},
        addProvider  : @escaping () -> Void = {},
        close        : @escaping () -> Void
    ) {
        self.sources       = sources
        self.maxWidth      = maxWidth
        self.maxHeight     = maxHeight
        self.choose        = choose
        self.list          = list
        self.openProviders = openProviders
        self.addProvider   = addProvider
        self.close         = close
        _browser           = State(
            initialValue: ComposerModelBrowser(
                for      : sources.selection,
                offered  : [],
                catalogue: { _ in [] }
            )
        )
    }

    static func width(within maxWidth: CGFloat) -> CGFloat {
        max(
            min(
                width,
                maxWidth
            ),
            0
        )
    }

    static func height(within maxHeight: CGFloat) -> CGFloat {
        max(
            min(
                height,
                maxHeight
            ),
            0
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField
                .padding(12)

            if let active = changedFrom {
                HStack(spacing: 6) {
                    Text("Active: \(active.model.isEmpty ? "Provider default" : active.model)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text("Next: \(sources.selection.model.isEmpty ? "Provider default" : sources.selection.model)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.horizontal, 12)
                .frame(
                    height   : Self.changeHeight,
                    alignment: .top
                )
            }

            HStack(
                alignment: .top,
                spacing  : 0
            ) {
                if isLoaded {
                    rail
                        .mask {
                            Self.scrollFade(isShown: railHasMore)
                        }

                    modelList
                        .padding(
                            [.leading, .trailing],
                            8
                        )
                        .mask {
                            Self.scrollFade(isShown: listHasMore)
                        }

                    if !browser.efforts.isEmpty {
                        // Gone before the glass runs on into the composer, like the rows on either side.
                        Divider()
                            .padding(
                                .top,
                                4
                            )
                            .mask {
                                Self.scrollFade(isShown: true)
                            }

                        effortColumn
                    }
                } else if showsSkeleton {
                    skeleton
                }
            }
            .frame(
                maxWidth : .infinity,
                maxHeight: .infinity,
                alignment: .topLeading
            )
        }
        .frame(
            width    : Self.width(within: maxWidth),
            height   : Self.height(within: maxHeight),
            alignment: .top
        )
        .background {
            // Bleeds past the top and sides so the scaffold still fills the glass when the spring
            // overshoots the panel's resting size; the composer's outline clips it.
            ComposerPopupFrame(
                band       : Self.bandHeight + (changedFrom == nil ? 0 : Self.changeHeight) + Self.scaffoldBleed,
                rail       : Self.railWidth + Self.scaffoldBleed,
                innerRadius: CoCoRadii.concentric(outer: Self.cornerRadius, padding: 8)
            )
            .fill(colorScheme == .dark ? Color.black.opacity(0.3) : Color.primary.opacity(0.045))
            // The panel has no bottom edge: its glass runs on into the composer.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.bandHeight)
                }
            }
            .padding(
                [.top, .leading, .trailing],
                -Self.scaffoldBleed
            )
        }
        .transaction { transaction in
            transaction.animation = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Models")
        .accessibilityAddTraits(.isModal)
        .task {
            isSearchFocused = true
        }
        .task(id: sources) {
            await load(sources)
        }
        .onChange(of: wanted, initial: true) {
            for provider in wanted { list(provider, false) }
        }
    }

    /// What the chat is with, while the next message goes to something else.
    private var changedFrom: ModelSelection? {
        browser.isSearching || sources.activeSelection == sources.selection ? nil : sources.activeSelection
    }

    /// Whose models are looked at. A search goes over those of every provider.
    private var wanted: [ModelProvider] {
        browser.isSearching ? browser.rail : [browser.provider]
    }

    private func choose(_ item: ComposerModelChoice.Item) {
        choose(item.selection, item.isCurrent || !item.hasEfforts)
    }

    private func choose(_ effort: ReasoningEffort) {
        var next = sources.selection
        next.effort = effort
        choose(next, next == sources.selection)
    }

    private var effortColumn: some View {
        ComposerEffortColumn(
            efforts    : browser.efforts,
            selected   : sources.selection.effort,
            highlighted: browser.region == .efforts ? browser.highlightedEffort : nil,
            provider   : browser.current,
            highlight  : { browser.highlight($0) },
            choose     : { choose($0) }
        )
        .padding(.horizontal, 8)
    }

    private func load(_ sources: ComposerModelBrowser.Sources) async {
        let clock        = ContinuousClock()
        let startedAt    = clock.now
        let skeletonTask: Task<Void, Never>? = isLoaded ? nil : Task {
            do {
                try await Task.sleep(for: ComposerLoadingSkeleton.threshold)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }

            showsSkeleton = true
            AccessibilityNotification.Announcement("Loading models").post()
        }

        let loaded = await ComposerModelBrowser.listing(sources)
        skeletonTask?.cancel()
        guard !Task.isCancelled else { return }

        if showsSkeleton {
            let revealDelay = ComposerLoadingSkeleton.reveal(
                readyAfter: startedAt.duration(to: clock.now)
            )
            do {
                try await Task.sleep(
                    until: startedAt.advanced(by: revealDelay),
                    clock: clock
                )
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
        }

        if isLoaded {
            browser = browser.relisted(loaded)
        } else {
            var initial = loaded
            if browser.isSearching {
                initial.search(browser.query)
            }
            browser  = initial
            isLoaded = true
        }
        showsSkeleton = false
    }

    private var skeleton: some View {
        let tileCount = ComposerModelChoice.providers(
            offered: sources.offered,
            current: sources.selection.provider
        ).count
        let rowWidths: [CGFloat] = [120, 96, 140, 108, 88, 128]

        return HStack(
            alignment: .top,
            spacing  : 0
        ) {
            VStack(spacing: 4) {
                ForEach(0..<tileCount, id: \.self) { _ in
                    CoCoRadii.shape(CoCoRadii.control)
                    .fill(.quaternary)
                    .frame(
                        width : 36,
                        height: 36
                    )
                }
            }
            .frame(width: Self.railWidth)

            VStack(
                alignment: .leading,
                spacing  : 2
            ) {
                placeholderBar(
                    width : 64,
                    height: 8
                )
                .frame(
                    height   : 20,
                    alignment: .bottom
                )
                .padding(
                    .bottom,
                    2
                )

                ForEach(rowWidths, id: \.self) { width in
                    VStack(
                        alignment: .leading,
                        spacing  : 6
                    ) {
                        placeholderBar(
                            width : width,
                            height: 10
                        )
                        placeholderBar(
                            width : 72,
                            height: 8
                        )
                    }
                    .frame(
                        maxWidth : .infinity,
                        minHeight: 40,
                        alignment: .leading
                    )
                }
            }
            .padding(
                .horizontal,
                18
            )
            .padding(
                .top,
                4
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading models")
    }

    private var waitingRows: some View {
        VStack(
            alignment: .leading,
            spacing  : 2
        ) {
            ForEach([120, 96] as [CGFloat], id: \.self) { width in
                VStack(
                    alignment: .leading,
                    spacing  : 6
                ) {
                    placeholderBar(
                        width : width,
                        height: 10
                    )
                    placeholderBar(
                        width : 72,
                        height: 8
                    )
                }
                .frame(
                    maxWidth : .infinity,
                    minHeight: 40,
                    alignment: .leading
                )
            }
        }
        .padding(
            .horizontal,
            10
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading models")
    }

    private func placeholderBar(
        width : CGFloat,
        height: CGFloat
    ) -> some View {
        RoundedRectangle(
            cornerRadius: height / 2,
            style       : .continuous
        )
        .fill(.quaternary)
        .frame(height: height)
        .frame(maxWidth: width)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(
                "Search Models",
                text: Binding(
                    get: { browser.query },
                    set: { query in
                        browser.search(query)
                    }
                )
            )
            .textFieldStyle(.plain)
            .focused($isSearchFocused)
            .onKeyPress(
                keys: [
                    .upArrow,
                    .downArrow,
                    .leftArrow,
                    .rightArrow,
                    .tab,
                    Self.backtab,
                    .return,
                    .space,
                    .escape,
                ]
            ) { press in
                handleKeyPress(press.key, isShifted: press.modifiers.contains(.shift))
            }
        }
        .font(.body)
        .padding(
            .horizontal,
            12
        )
        .frame(height: 32)
        .background(
            .quaternary.opacity(0.6),
            in: Capsule()
        )
    }

    /// What Shift and Tab type together.
    private static let backtab = KeyEquivalent("\u{19}")

    private func handleKeyPress(
        _ key    : KeyEquivalent,
        isShifted: Bool
    ) -> KeyPress.Result {
        guard isLoaded || key == .escape else {
            return key == .leftArrow || key == .rightArrow || key == .space ? .ignored : .handled
        }

        let mappedKey: ComposerModelBrowser.Key
        switch key {
            case .upArrow:
                mappedKey = .up
            case .downArrow:
                mappedKey = .down
            case .leftArrow:
                mappedKey = .left
            case .rightArrow:
                mappedKey = .right
            case .tab:
                mappedKey = isShifted ? .backtab : .tab
            case Self.backtab:
                mappedKey = .backtab
            case .return:
                mappedKey = .enter
            case .space:
                mappedKey = .space
            default:
                close()
                return .handled
        }

        switch browser.press(mappedKey) {
            case .handled:
                return .handled
            case .ignored:
                return .ignored
            case .choose(let item):
                choose(item)
                return .handled
            case .setEffort(let effort):
                choose(effort)
                return .handled
        }
    }

    private var rail: some View {
        ScrollViewReader { proxy in
            ScrollView(
                .vertical,
                showsIndicators: false
            ) {
                VStack(spacing: 4) {
                    providerTiles
                    addProviderButton
                }
                .padding(
                    .horizontal,
                    8
                )
            }
            .scrollBounceBehavior(
                .basedOnSize,
                axes: .vertical
            )
            .contentMargins(
                .bottom,
                Self.listBottomInset,
                for: .scrollContent
            )
            .onScrollGeometryChange(for: Bool.self, of: Self.hasMoreBelow) { _, hasMore in
                railHasMore = hasMore
            }
            .onChange(of: browser.provider) { _, next in
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo(next)
                }
            }
            .frame(width: Self.railWidth)
        }
    }

    /// Whether a scroll view's content continues below its visible bottom edge.
    nonisolated static func hasMoreBelow(_ geometry: ScrollGeometry) -> Bool {
        // The visible rect spans the content margins too, so at the very end it reaches the
        // bottom margin's far edge.
        geometry.visibleRect.maxY < geometry.contentSize.height + geometry.contentInsets.bottom - 1
    }

    /// Lets a list's bottom edge fade into the glass, hinting at the rows still below it.
    static func scrollFade(isShown: Bool) -> some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(
                colors    : [.black, .black.opacity(isShown ? 0 : 1)],
                startPoint: .top,
                endPoint  : .bottom
            )
            .frame(height: scrollFadeHeight)
        }
        .animation(
            .easeOut(duration: 0.15),
            value: isShown
        )
    }

    private var providerTiles: some View {
        VStack(spacing: 4) {
            ForEach(browser.rail) { provider in
                railButton(provider)
                    .id(provider)
            }
        }
        .accessibilityRepresentation {
            Picker(
                "Provider",
                selection: Binding(
                    get: { browser.provider },
                    set: { provider in
                        browser.show(provider)
                    }
                )
            ) {
                ForEach(browser.rail) { provider in
                    Text(railLabel(provider))
                        .tag(provider)
                }
            }
            .pickerStyle(.radioGroup)
        }
    }

    private func railButton(_ provider: ModelProvider) -> some View {
        let isShown       = provider == browser.provider && !browser.isSearching
        let isUnconnected = browser.isUnconnected(provider)
        let isKeyboard    = isShown && browser.region == .rail
        let fillOpacity   = isShown ? 0.9 : (hoveredProvider == provider ? 0.5 : 0)

        return Button {
            browser.show(provider)
        } label: {
            ProviderIcon(
                provider: provider,
                size    : 16,
                weight  : isShown ? .semibold : .regular
            )
            .foregroundStyle(isShown ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .opacity(isUnconnected ? 0.5 : 1)
                .frame(
                    width : 36,
                    height: 36
                )
                .background(
                    .quaternary.opacity(fillOpacity),
                    in: CoCoRadii.shape(CoCoRadii.control)
                )
                .overlay {
                    if isKeyboard {
                        CoCoRadii.shape(CoCoRadii.control)
                        .strokeBorder(
                            .secondary,
                            lineWidth: 1
                        )
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            hoveredProvider = isHovering
                ? provider
                : (hoveredProvider == provider ? nil : hoveredProvider)
        }
        .help(railLabel(provider))
    }

    private var addProviderButton: some View {
        Button {
            showProviderSettings(leaving: addProvider)
        } label: {
            Image(systemName: "plus")
                .font(
                    .system(
                        size  : 14,
                        weight: .medium
                    )
                )
                .foregroundStyle(isAddHovered ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .frame(
                    width : 36,
                    height: 36
                )
                .background(
                    .quaternary.opacity(isAddHovered ? 0.5 : 0),
                    in: CoCoRadii.shape(CoCoRadii.control)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isAddHovered = hovering
        }
        .help("Add Provider")
        .accessibilityLabel("Add Provider")
        .accessibilityHint("Opens provider settings")
    }

    private func railLabel(_ provider: ModelProvider) -> String {
        if browser.isUnconnected(provider) { return "\(provider.title), Not Connected" }

        return browser.hasOwnPart(provider) ? provider.title : "\(provider.title) via \(ModelProvider.cliProxy.title)"
    }

    private var modelList: some View {
        let rows = browser.rows

        return ScrollViewReader { proxy in
            ScrollView(
                .vertical,
                showsIndicators: false
            ) {
                LazyVStack(
                    alignment: .leading,
                    spacing  : 2
                ) {
                    if !browser.isSearching, browser.hasOwnPart(browser.provider) {
                        sectionHeader(
                            browser.provider,
                            in     : browser.provider,
                            isFirst: true
                        )
                        note(on: browser.provider)
                    }

                    ForEach(
                        Array(rows.enumerated()),
                        id: \.element.selection
                    ) { index, item in
                        let provider = item.selection.provider
                        if browser.startsGroup(at: index, in: rows) {
                            sectionHeader(
                                provider,
                                in     : browser.section(of: item),
                                isFirst: index == 0 && (browser.isSearching || !browser.hasOwnPart(browser.provider))
                            )
                            if !browser.isSearching { note(on: provider) }
                        }

                        ConversationModelRow(
                            title        : item.title,
                            subtitle     : item.detail,
                            heading      : provider.title,
                            isSelected   : item.isCurrent,
                            isHighlighted: browser.region == .list && browser.highlighted == index
                        ) {
                            choose(item)
                        }
                        .id(item.selection)
                        .onHover { isHovering in
                            if isHovering {
                                hoveredRow = index
                                browser.highlight(index)
                            } else if hoveredRow == index {
                                hoveredRow = nil
                            }
                        }
                    }

                    if browser.isSearching, rows.isEmpty {
                        emptyNote("No Models Match “\(browser.query)”")
                    }

                    if browser.hasNothingUsable, !browser.isSearching {
                        disconnectedState
                    }
                }
                // Pinned to the scroll view's own width so rows truncate instead of
                // overflowing sideways; the lock removes AppKit's horizontal rubber-band.
                .frame(
                    width    : listWidth > 0 ? listWidth : nil,
                    alignment: .leading
                )
                .background {
                    HorizontalScrollLock()
                }
            }
            // A scroll view is as wide as what is in it, which is as wide as it was. It has to be told to take the room
            // the efforts leave, and to give it back.
            .frame(
                minWidth: 0,
                maxWidth: .infinity
            )
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                listWidth = width
            }
            .scrollBounceBehavior(
                .basedOnSize,
                axes: [.horizontal, .vertical]
            )
            .contentMargins(
                .top,
                4,
                for: .scrollContent
            )
            .contentMargins(
                .bottom,
                Self.listBottomInset,
                for: .scrollContent
            )
            .onScrollGeometryChange(for: Bool.self, of: Self.hasMoreBelow) { _, hasMore in
                listHasMore = hasMore
            }
            .onChange(of: browser.highlighted) {
                // The row under the pointer is already in view; scrolling to it would slide the
                // list beneath the pointer.
                guard let index = browser.highlighted,
                      index != hoveredRow,
                      rows.indices.contains(index) else { return }

                proxy.scrollTo(rows[index].selection)
            }
        }
    }

    /// Heads the models of `provider`. Those it carries for another section say so, as a chat with them goes through it.
    private func sectionHeader(
        _ provider: ModelProvider,
        in section: ModelProvider,
        isFirst   : Bool
    ) -> some View {
        let title = provider == section
            ? provider.title
            : browser.isSearching ? "\(section.title) via \(provider.title)" : "Via \(provider.title)"

        return HStack(
            alignment: .bottom,
            spacing  : 6
        ) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SidebarInk.quiet)

                if provider == browser.current && !browser.isConnected {
                    Text("Not Connected")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if !browser.isSearching, sources.offered.contains(provider) {
                Spacer(minLength: 0)
                // The models of an API profile are read when it is tested in Settings.
                if APIProfileKind(provider: provider) == nil {
                    reloadButton(provider)
                } else {
                    testButton(provider)
                }
            }
        }
        .padding(
            .horizontal,
            10
        )
        .frame(
            height   : 20,
            alignment: .bottom
        )
        .padding(
            .top,
            isFirst ? 0 : 8
        )
        .padding(
            .bottom,
            2
        )
    }

    private func reloadButton(_ provider: ModelProvider) -> some View {
        Button {
            list(provider, true)
        } label: {
            headerSymbol("arrow.clockwise")
        }
        .buttonStyle(.plain)
        .keyboardShortcut("r")
        .disabled(browser.waiting.contains(provider))
        .help("Reload Models")
        .accessibilityLabel("Reload Models")
    }

    private func testButton(_ provider: ModelProvider) -> some View {
        Button {
            showProviderSettings(leaving: openProviders)
        } label: {
            headerSymbol("gearshape")
        }
        .buttonStyle(.plain)
        .help("Test \(provider.title) in Settings")
        .accessibilityLabel("Test \(provider.title) in Settings")
    }

    private func headerSymbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.caption.weight(.semibold))
            .foregroundStyle(SidebarInk.quiet)
            .frame(
                width    : 20,
                height   : 20,
                alignment: .bottomTrailing
            )
            .contentShape(Rectangle())
    }

    /// Under the heading of `provider`: that its models are on their way, or why there are none.
    @ViewBuilder
    private func note(on provider: ModelProvider) -> some View {
        if browser.waiting.contains(provider) {
            waitingRows
        } else {
            switch sources.state(of: provider) {
                case .loading, .listed:
                    EmptyView()
                case .failed(let reason):
                    stateNote(reason, symbol: "exclamationmark.triangle.fill")
                case .empty(let hint):
                    stateNote(hint)
            }
        }
    }

    private func stateNote(
        _ text: String,
        symbol: String? = nil
    ) -> some View {
        HStack(
            alignment: .firstTextBaseline,
            spacing  : 6
        ) {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
            }
            Text(text)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .font(.caption)
        .padding(
            .horizontal,
            10
        )
        .padding(
            .bottom,
            6
        )
        .frame(
            maxWidth : .infinity,
            alignment: .leading
        )
        .help(text)
        .accessibilityElement(children: .combine)
    }

    private var disconnectedState: some View {
        VStack(
            alignment: .leading,
            spacing  : 8
        ) {
            Text("No signed-in providers")
                .font(.callout)
                .foregroundStyle(.secondary)

            Button("Open Provider Settings…") {
                showProviderSettings(leaving: openProviders)
            }
        }
        .padding(
            .horizontal,
            10
        )
        .padding(
            .vertical,
            8
        )
    }

    /// Opens Settings on its providers. `leave` is last: it closes the panel this is in.
    private func showProviderSettings(leaving leave: () -> Void) {
        NotificationCenter.default.post(name: Self.providersRequested, object: nil)
        openSettings()
        leave()
    }

    private func emptyNote(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .truncationMode(.middle)
            .padding(
                .horizontal,
                10
            )
            .frame(
                maxWidth : .infinity,
                minHeight: 32,
                alignment: .leading
            )
    }
}
#endif
