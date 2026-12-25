#if os(macOS)
import SwiftUI

/// The next version in the toolbar: what it is at, in a word, and the card it opens. It comes and goes by itself and
/// never takes the keyboard. Only it follows a download, not the window.
struct UpdateBadge: View {

    /// The room it takes from the chat's title, at its longest words.
    static let width: CGFloat = 116

    @Bindable
    var model: UpdateModel

    let theme: CoCoTheme

    @State
    private var isShown = false

    @State
    private var isHovered = false

    /// Goes up when it is there, for light to cross it once.
    @State
    private var arrivals = 0

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var isReady: Bool {
        if case .readyToRestart = model.state { true } else { false }
    }

    private var words: String {
        switch model.state {
        case .idle:                          "Update"
        case .checking:                      "Checking…"
        case .upToDate:                      "Up to date"
        case .available:                     "Update"
        case .downloading(let progress, _, _): UpdateWording.percent(progress)
        case .verifying:                     "Verifying"
        case .readyToRestart:                "Restart"
        case .failed:                        "Update failed"
        }
    }

    private var spoken: String {
        switch model.state {
        case .available(let version, _, _):    "Update to CoCo \(version) available"
        case .downloading(let progress, _, _): "Downloading update, \(UpdateWording.percent(progress))"
        case .verifying:                       "Verifying update"
        case .readyToRestart(let version):     "Restart to update to CoCo \(version)"
        default:                               words
        }
    }

    var body: some View {
        let accent = Color(theme.accentColorName)
        let filled = theme.prominent(in: colorScheme)

        Button {
            model.isCardPresented.toggle()
        } label: {
            HStack(spacing: 5) {
                mark
                    .frame(width: 13, height: 13)
                Text(words)
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.opacity)
            }
            .foregroundStyle(isReady ? filled.ink : accent.legible(in: colorScheme, on: theme, tint: 0.24))
            .padding(.leading, 8)
            .padding(.trailing, 10)
            .frame(height: 26)
            .background {
                Capsule().fill(isReady ? filled.fill : accent.opacity(isHovered ? 0.24 : 0.16))
            }
            .modifier(ArrivalSheen(arrivals: arrivals, cornerRadius: 13, isOnAccent: isReady))
            .contentShape(Capsule())
        }
        .buttonStyle(SteadyButtonStyle())
        .onHover { isHovered = $0 }
        .animation(reducesMotion ? nil : .spring(duration: 0.36, bounce: 0.16), value: words.count)
        .animation(.easeOut(duration: 0.2), value: isReady)
        .scaleEffect(isShown || reducesMotion ? 1 : 0.7)
        .blur(radius: isShown || reducesMotion ? 0 : 6)
        .opacity(isShown ? 1 : 0)
        .onAppear {
            withAnimation(reducesMotion ? .linear(duration: 0.15) : .spring(duration: 0.5, bounce: 0.28)) {
                isShown = true
            } completion: {
                arrivals += 1
            }
        }
        .onChange(of: isReady) { _, isReady in
            if isReady { arrivals += 1 }
        }
        .help(spoken)
        .accessibilityLabel(spoken)
        .popover(isPresented: $model.isCardPresented, arrowEdge: .bottom) {
            UpdateCard(model: model)
                .environment(\.cocoTheme, theme)
                .tint(accent)
        }
    }

    /// A ring while there is something to wait for. It does not turn: the words say that it goes on.
    @ViewBuilder
    private var mark: some View {
        switch model.state {
        case .downloading(let progress, _, _):
            ring(progress)
        case .checking:
            ring(0.25)
        case .verifying:
            ring(1)
        case .upToDate:
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .bold))
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
        case .readyToRestart:
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 10.5, weight: .bold))
        case .idle, .available:
            Image(systemName: "arrow.down")
                .font(.system(size: 10.5, weight: .bold))
        }
    }

    private func ring(_ progress: Double) -> some View {
        ZStack {
            Circle()
                .stroke(.foreground.opacity(0.28), lineWidth: 2)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(.foreground, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(1)
    }
}
#endif
