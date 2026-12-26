#if os(macOS)
import SwiftUI

/// ComposerModelPopover renders the Liquid Glass model and provider browser anchored above the composer.
struct ComposerModelPopover: View {

    static let width : CGFloat = 336
    static let height: CGFloat = 360
    static let cornerRadius: CGFloat = CoCoRadii.sheet

    private static let railWidth: CGFloat = 52
    private static let bandHeight: CGFloat = 56
    private static let scaffoldBleed: CGFloat = 24

    /// Height over which a list's bottom edge fades while more of it lies below.
    private static let scrollFadeHeight: CGFloat = 36

    /// Room left under the last provider and model once a list is scrolled to its end.
    private static let listBottomInset: CGFloat = 24

    let sources      : ComposerModelBrowser.Sources
    let maxWidth     : CGFloat
    let maxHeight    : CGFloat
    let choose       : (ModelSelection) -> Void
    let openProviders: () -> Void
    let addProvider  : () -> Void
    let onInspectProvider: (ModelProvider) -> Void
    let onDisableProvider: ((ModelProvider) -> Void)?
    let onDisableModel: ((ModelProvider, String) -> Void)?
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

    init(
        sources      : ComposerModelBrowser.Sources,
        maxWidth     : CGFloat = ComposerModelPopover.width,
        maxHeight    : CGFloat,
        choose       : @escaping (ModelSelection) -> Void,
        openProviders: @escaping () -> Void = {},
        addProvider  : @escaping () -> Void = {},
        onInspectProvider: @escaping (ModelProvider) -> Void = { _ in },
        onDisableProvider: ((ModelProvider) -> Void)? = nil,
        onDisableModel: ((ModelProvider, String) -> Void)? = nil,
        close        : @escaping () -> Void
    ) {
        self.sources       = sources
        self.maxWidth      = maxWidth
        self.maxHeight     = maxHeight
        self.choose        = choose
        self.openProviders = openProviders
        self.addProvider   = addProvider
        self.onInspectProvider = onInspectProvider
        self.onDisableProvider = onDisableProvider
        self.onDisableModel = onDisableModel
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

            if let errorMessage = sources.errors[browser.provider], !browser.isSearching {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                    Text(errorMessage)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            } else if let active = sources.activeSelection,
                      active != sources.selection,
                      !browser.isSearching {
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
                .padding(.bottom, 6)
            }

            HStack(
                alignment: .top,
                spacing  : 0
            ) {
                if isLoaded {
                    rail
                        .mask {
                            scrollFade(isShown: railHasMore)
                        }

                    modelList
                        .padding(
                            [.leading, .trailing],
                            8
                        )
                        .mask {
                            scrollFade(isShown: listHasMore)
                        }
                } else if showsSkeleton {
                    skeleton
                }
            }
            .frame(
                maxHeight: .infinity,
                alignment: .top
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
                band       : Self.bandHeight + Self.scaffoldBleed,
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
        .onChange(of: browser.provider) { _, next in
            if isLoaded { onInspectProvider(next) }
        }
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
            onInspectProvider(browser.provider)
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
                    .return,
                    .escape,
                ]
            ) { press in
                handleKeyPress(press.key)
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

    private func handleKeyPress(_ key: KeyEquivalent) -> KeyPress.Result {
        guard isLoaded || key == .escape else {
            return key == .leftArrow || key == .rightArrow ? .ignored : .handled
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
                mappedKey = .tab
            case .return:
                mappedKey = .enter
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
                choose(item.selection)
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
    private nonisolated static func hasMoreBelow(_ geometry: ScrollGeometry) -> Bool {
        // The visible rect spans the content margins too, so at the very end it reaches the
        // bottom margin's far edge.
        geometry.visibleRect.maxY < geometry.contentSize.height + geometry.contentInsets.bottom - 1
    }

    /// Lets a list's bottom edge fade into the glass, hinting at the rows still below it.
    private func scrollFade(isShown: Bool) -> some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(
                colors    : [.black, .black.opacity(isShown ? 0 : 1)],
                startPoint: .top,
                endPoint  : .bottom
            )
            .frame(height: Self.scrollFadeHeight)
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
        let isUnconnected = provider == browser.current && !browser.isConnected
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
        .contextMenu {
            if let onDisableProvider,
               sources.offered.contains(provider), sources.offered.count > 1 {
                Button("Hide \(provider.title)") { onDisableProvider(provider) }
            }
            if onDisableProvider != nil {
                Button("Manage Providers…") { openProviders() }
            }
        }
    }

    private var addProviderButton: some View {
        Button(action: addProvider) {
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
        provider == browser.current && !browser.isConnected
            ? "\(provider.title), Not Connected"
            : provider.title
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
                    if !browser.isSearching {
                        sectionHeader(
                            browser.provider,
                            isFirst: true
                        )
                    }

                    ForEach(
                        Array(rows.enumerated()),
                        id: \.element.selection
                    ) { index, item in
                        let provider = item.selection.provider
                        if browser.isSearching,
                           index == 0 || rows[index - 1].selection.provider != provider {
                            sectionHeader(
                                provider,
                                isFirst: index == 0
                            )
                        }

                        ConversationModelRow(
                            title        : item.title,
                            subtitle     : item.detail,
                            heading      : provider.title,
                            isSelected   : item.isCurrent,
                            isHighlighted: browser.region == .list && browser.highlighted == index
                        ) {
                            choose(item.selection)
                        }
                        .id(item.selection)
                        .contextMenu {
                            if onDisableModel != nil && !item.selection.model.isEmpty {
                                Button("Hide \(item.title)") {
                                    onDisableModel?(provider, item.selection.model)
                                }
                            }
                        }
                        .onHover { isHovering in
                            if isHovering {
                                hoveredRow = index
                                browser.highlight(index)
                            } else if hoveredRow == index {
                                hoveredRow = nil
                            }
                        }
                    }

                    if !browser.isSearching, browser.waiting.contains(browser.provider) {
                        waitingRows
                    } else if rows.isEmpty {
                        emptyNote(emptyListMessage)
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

    private func sectionHeader(
        _ provider: ModelProvider,
        isFirst   : Bool
    ) -> some View {
        HStack(spacing: 6) {
            Text(provider.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            if provider == browser.current && !browser.isConnected {
                Text("Not Connected")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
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
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var emptyListMessage: String {
        if !browser.isSearching && browser.hasDisabledModels[browser.provider] == true {
            return "All models hidden in Settings"
        }
        return browser.isSearching
            ? "No Models Match “\(browser.query)”"
            : "Provider default (no models advertised)"
    }

    private var disconnectedState: some View {
        VStack(
            alignment: .leading,
            spacing  : 8
        ) {
            Text("No Provider Connected")
                .font(.callout)
                .foregroundStyle(.secondary)

            Button(
                "Providers…",
                action: openProviders
            )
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
