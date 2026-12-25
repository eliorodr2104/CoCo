#if os(macOS)
import SwiftUI

/// The next version in the toolbar: a sign of what it is at, on the toolbar's own glass, and the card it opens. It is as
/// large whatever it shows, so nothing beside it moves. Only it follows a download, not the window.
struct UpdateBadge: View {

    /// The room it takes from the chat's title, with the space after it.
    static let width: CGFloat = 48

    private static let side: CGFloat = 19

    @Bindable
    var model: UpdateModel

    let theme: CoCoTheme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// How much is there, while there is something to wait for.
    private var progress: Double? {
        if case .downloading(let progress, _, _) = model.state { progress } else { nil }
    }

    private var symbolName: String {
        switch model.state {
        case .idle, .available, .downloading: "arrow.down"
        case .checking:                       "magnifyingglass"
        case .upToDate:                       "checkmark"
        case .verifying:                      UpdateMontagePhase.shield
        case .readyToRestart:                 "arrow.clockwise"
        case .failed:                         "exclamationmark"
        }
    }

    private var spoken: String {
        switch model.state {
        case .idle:                            "Update"
        case .checking:                        "Checking for updates"
        case .upToDate:                        "CoCo is up to date"
        case .available(let version, _):       "Update to CoCo \(version) available"
        case .downloading(let progress, _, _): "Downloading update, \(UpdateWording.percent(progress))"
        case .verifying:                       "Verifying update"
        case .readyToRestart(let version):     "Restart to update to CoCo \(version)"
        case .failed:                          "Update failed"
        }
    }

    var body: some View {
        let accent = UpdateInk.accent(in: colorScheme, on: theme)
        let color  = model.state == .verifying ? UpdateInk.amber(in: colorScheme) : accent

        Button {
            model.isCardPresented.toggle()
        } label: {
            ZStack {
                ring(accent)
                UpdateSymbol(name: symbolName, color: color)
                    .font(.system(size: 14, weight: .bold))
                    // Small enough for the ring to go around it.
                    .scaleEffect(progress == nil ? 1 : 0.62)
            }
            .frame(width: Self.side, height: Self.side)
            .animation(reducesMotion ? .linear(duration: 0.15) : .spring(duration: 0.4, bounce: 0.2), value: progress == nil)
        }
        .tint(accent)
        .help(spoken)
        .accessibilityLabel(spoken)
        .popover(isPresented: $model.isCardPresented, arrowEdge: .bottom) {
            UpdateCard(model: model)
                .environment(\.cocoTheme, theme)
                .tint(accent)
        }
    }

    /// In the accent and around an arrow, unlike the one of the context, which is grey and empty.
    private func ring(_ accent: Color) -> some View {
        ZStack {
            Circle()
                .stroke(accent.opacity(0.28), lineWidth: 1.5)
            Circle()
                .trim(from: 0, to: progress ?? 1)
                .stroke(accent, style: StrokeStyle(lineWidth: 2.75, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(1)
        .opacity(progress == nil ? 0 : 1)
        .scaleEffect(progress == nil && !reducesMotion ? 0.6 : 1)
    }
}
#endif
