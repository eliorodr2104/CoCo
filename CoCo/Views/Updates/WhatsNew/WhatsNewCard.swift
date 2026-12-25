#if os(macOS)
import SwiftUI

/// What a new version brought, over the workspace: its highlights one beside the other, and a sketch that turns from one
/// into the next. A click or the arrows choose; Escape, Return or “Got it” end it.
struct WhatsNewCard: View {

    private static let tabWidth  : CGFloat = 176
    private static let iconWidth : CGFloat = 40
    private static let tabHeight : CGFloat = 38
    private static let inset     : CGFloat = 24
    private static let gap       : CGFloat = 20
    private static let cardRadius: CGFloat = 28

    let highlights: ReleaseHighlights
    let onOpen    : (SettingsTab) -> Void
    let onDismiss : () -> Void

    @State
    private var chosen = 0

    @State
    private var hovered: Int?

    @State
    private var anchor = NSView()

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    init(
        highlights: ReleaseHighlights,
        chosen    : Int = 0,
        onOpen    : @escaping (SettingsTab) -> Void,
        onDismiss : @escaping () -> Void
    ) {
        self.highlights = highlights
        self.onOpen     = onOpen
        self.onDismiss  = onDismiss
        _chosen = State(initialValue: chosen)
    }

    private var accent: Color {
        Color(theme.accentColorName).legible(in: colorScheme, on: theme, tint: 0.18)
    }

    var body: some View {
        GeometryReader { window in
            let full     = Self.tabWidth + Self.gap + HighlightSketch.size.width + 2 * Self.inset
            let hasNames = window.size.width >= full + 40

            ZStack {
                Color.black.opacity(colorScheme == .dark ? 0.5 : 0.22)
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    .accessibilityHidden(true)

                card(hasNames: hasNames)
                    .background {
                        WindowAnchor(view: anchor)
                        OutsideDismissal(isActive: true, onDismiss: onDismiss, onOutside: {}, onArrow: step)
                    }
            }
            .frame(width: window.size.width, height: window.size.height)
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal)
        .onAppear {
            // Or the arrows and the letters would still go to the composer behind it.
            Task { anchor.window?.makeFirstResponder(nil) }
        }
    }

    private func card(hasNames: Bool) -> some View {
        let shape = CoCoRadii.shape(Self.cardRadius)
        let item  = highlights.items[chosen]

        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 1) {
                Text("What’s new")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(accent)
                Text("CoCo \(highlights.version)")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.4)
                    .accessibilityAddTraits(.isHeader)
            }

            HStack(alignment: .top, spacing: Self.gap) {
                tabs(hasNames: hasNames)

                VStack(alignment: .leading, spacing: 0) {
                    HighlightSketchView(sketch: item.sketch)
                        .background(Color(theme.groundColorName), in: CoCoRadii.shape(CoCoRadii.card))
                        .overlay {
                            CoCoRadii.shape(CoCoRadii.card).strokeBorder(Color.primary.opacity(0.08))
                        }
                    words(of: item)
                        .padding(.top, 14)
                }
                .frame(width: HighlightSketch.size.width)
            }

            HStack(spacing: 10) {
                Text("← → to look around")
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsInk.quiet)
                    .accessibilityHidden(true)
                Spacer(minLength: 8)
                if let action = item.action {
                    Button(action.title) { onOpen(action.tab) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .tint(.primary)
                        // The glass leaves its own ground too faint in light.
                        .background(Color.primary.opacity(0.06), in: Capsule())
                        .id(action.title)
                        .transition(.opacity)
                }
                Button("Got it", action: onDismiss)
                    .buttonStyle(UpdateProminentButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .animation(.easeOut(duration: 0.2), value: chosen)
        }
        .padding(Self.inset)
        .fixedSize()
        // Under the glass, for the words to be as easy to read over any chat.
        .background(Color(theme.surfaceColorName).opacity(0.88), in: shape)
        .liquidGlassSurface(in: shape)
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.2), radius: 40, y: 18)
    }

    // MARK: Highlights

    private func tabs(hasNames: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            CoCoRadii.shape(CoCoRadii.control)
                .fill(Color(theme.accentColorName).opacity(0.18))
                .frame(height: Self.tabHeight)
                .offset(y: CGFloat(chosen) * (Self.tabHeight + 4))
                .animation(reducesMotion ? nil : .spring(duration: 0.34, bounce: 0.2), value: chosen)

            VStack(spacing: 4) {
                ForEach(highlights.items.indices, id: \.self) { index in
                    let item     = highlights.items[index]
                    let isChosen = index == chosen
                    Button {
                        choose(index)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: item.symbolName)
                                .font(.system(size: 13, weight: .medium))
                                .frame(width: 20)
                            if hasNames {
                                Text(item.title)
                                    .font(.system(size: 13, weight: isChosen ? .semibold : .regular))
                                Spacer(minLength: 0)
                            }
                        }
                        .foregroundStyle(isChosen ? accent : SettingsInk.quiet)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.tabHeight)
                        .background(
                            Color.primary.opacity(hovered == index && !isChosen ? 0.06 : 0),
                            in: CoCoRadii.shape(CoCoRadii.control)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SteadyButtonStyle())
                    .onHover { hovered = $0 ? index : hovered == index ? nil : hovered }
                    .help(hasNames ? "" : item.title)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
        }
        .frame(width: hasNames ? Self.tabWidth : Self.iconWidth)
    }

    private func words(of item: ReleaseHighlight) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold))
                Text(item.summary)
                    .font(.system(size: 13))
                    .foregroundStyle(SettingsInk.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(item.id)
            .transition(reducesMotion ? .opacity : AnyTransition(.blurReplace))
        }
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
        .animation(.easeInOut(duration: reducesMotion ? 0.15 : 0.32), value: chosen)
        .accessibilityElement(children: .combine)
    }

    private func step(_ by: Int) {
        let count = highlights.items.count
        choose((chosen + by + count) % count)
    }

    private func choose(_ index: Int) {
        guard index != chosen else { return }

        chosen = index
        let item = highlights.items[index]
        AccessibilityNotification.Announcement("\(item.title). \(item.summary)").post()
    }
}
#endif
