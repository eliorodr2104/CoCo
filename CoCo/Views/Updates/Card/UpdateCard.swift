#if os(macOS)
import SwiftUI

/// What the toolbar's badge opens: the new version and what it brings, its download, and the restart it ends in. It is as
/// tall all the way, so the button a download turns into has its place from the start.
struct UpdateCard: View {

    static let width : CGFloat = 320
    private static let inset : CGFloat = 20
    private static let height: CGFloat = 252
    /// The rest is said once it is installed.
    private static let shownNotes = 3

    let model: UpdateModel

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.openURL)
    private var openURL

    /// What the card is about; a change of it is a change of picture.
    private var scene: Int {
        switch model.state {
        case .idle, .checking, .upToDate:               0
        case .available:                                1
        case .downloading, .verifying, .readyToRestart: 2
        case .failed:                                   3
        }
    }

    var body: some View {
        ZStack {
            switch model.state {
            case .idle, .checking, .upToDate:
                message(
                    symbolName: "checkmark",
                    title     : model.state == .checking ? "Checking for updates…" : "You’re up to date",
                    detail    : "CoCo \(model.currentVersion) is what you have."
                )
            case .available(let version, let notes, let size):
                offer(of: version, notes: notes, size: size)
            case .downloading, .verifying, .readyToRestart:
                if let phase = UpdateMontagePhase(model.state) {
                    montage(phase)
                }
            case .failed(let text):
                failure(text)
            }
        }
        .frame(width: Self.width - 2 * Self.inset, height: Self.height)
        .padding(Self.inset)
        .animation(.easeInOut(duration: reducesMotion ? 0.12 : 0.32), value: scene)
    }

    private var change: AnyTransition {
        reducesMotion ? .opacity : AnyTransition(.blurReplace)
    }

    // MARK: The new version

    private func offer(
        of version: String,
        notes     : [String],
        size      : Int64?
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Update available")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SettingsInk.quiet)

            HStack(spacing: 9) {
                Text(model.currentVersion)
                    .foregroundStyle(SettingsInk.quiet)
                Image(systemName: "arrow.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(theme.accentColorName).legible(in: colorScheme, on: theme))
                Text(version)
            }
            .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.top, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("From version \(model.currentVersion) to \(version)")

            VStack(alignment: .leading, spacing: 9) {
                ForEach(notes.prefix(Self.shownNotes), id: \.self) { line in
                    let parts = UpdateNotes.parts(of: line)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(parts.name)
                            .font(.system(size: 12.5, weight: .semibold))
                        if let detail = parts.detail {
                            Text(detail)
                                .font(.system(size: 11.5))
                                .foregroundStyle(SettingsInk.quiet)
                        }
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                }
                if notes.count > Self.shownNotes {
                    Text("and \(notes.count - Self.shownNotes) more")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsInk.quiet)
                }
            }
            .padding(.top, 14)

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                if let size {
                    Text(UpdateWording.size(size))
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(SettingsInk.quiet)
                }
                Spacer(minLength: 8)
                quiet("Later", action: model.later)
                Button("Update", action: model.update)
                    .buttonStyle(UpdateProminentButtonStyle())
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .transition(change)
    }

    // MARK: The download

    private func montage(_ phase: UpdateMontagePhase) -> some View {
        ZStack(alignment: .top) {
            UpdateMontage(phase: phase)

            VStack(spacing: 0) {
                emblem(phase)
                    .frame(height: 48)
                MetalBlurText(
                    phase.title,
                    font    : .systemFont(ofSize: 14, weight: .semibold),
                    duration: 0.5
                )
                .padding(.top, 8)
                detail(phase)
                    .font(.system(size: 11.5).monospacedDigit())
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
            .padding(.top, 58)
            .frame(maxWidth: .infinity)

            controls(phase)
        }
        .animation(.easeInOut(duration: reducesMotion ? 0.12 : 0.34), value: phase.title)
        .transition(change)
    }

    /// How much there is, then what happens to it.
    private func emblem(_ phase: UpdateMontagePhase) -> some View {
        ZStack {
            switch phase {
            case .downloading(let progress):
                Text(UpdateWording.percent(progress))
                    .font(.system(size: 38, weight: .bold, design: .rounded).monospacedDigit())
                    .transition(change)
            case .verifying:
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 32, weight: .medium))
                    .transition(change)
            case .ready:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(Color(theme.accentColorName).legible(in: colorScheme, on: theme))
                    .transition(change)
            }
        }
        .accessibilityHidden(phase == .verifying || phase == .ready)
    }

    @ViewBuilder
    private func detail(_ phase: UpdateMontagePhase) -> some View {
        switch phase {
        case .downloading:
            if case .downloading(_, let received, let total) = model.state {
                Text(UpdateWording.received(received, of: total))
                    .foregroundStyle(SettingsInk.quiet)
            }
        case .verifying:
            Text("Making sure it comes from CoCo")
                .foregroundStyle(SettingsInk.quiet)
        case .ready:
            if let warning = model.restartWarning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.orange.legible(in: colorScheme, on: theme))
            } else {
                Text("Your chats are saved first.")
                    .foregroundStyle(SettingsInk.quiet)
            }
        }
    }

    @ViewBuilder
    private func controls(_ phase: UpdateMontagePhase) -> some View {
        let button = UpdateMontageView.buttonHeight

        if phase == .ready {
            // The montage has drawn its ground by the time the words are there.
            Button {
                Task { await model.restart() }
            } label: {
                Text("Restart to Update")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.prominent(in: colorScheme).ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: button)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(model.isRestarting)
            .offset(y: UpdateMontageView.buttonY - button / 2)
            .transition(.asymmetric(
                insertion: change.animation(.easeOut(duration: 0.24).delay(reducesMotion ? 0 : 0.4)),
                removal  : .opacity
            ))
        }
        Group {
            switch phase {
            case .downloading: quiet("Cancel", action: model.cancel)
            case .verifying:   EmptyView()
            case .ready:       quiet("Later", action: model.later).help("It is installed when you quit CoCo")
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    // MARK: The rest

    private func failure(_ text: String) -> some View {
        message(symbolName: "exclamationmark", title: "The update didn’t go through", detail: text) {
            quiet("Later", action: model.later)
            if model.problem == nil {
                Button("Try Again") { model.check() }
                    .buttonStyle(UpdateProminentButtonStyle())
            } else if let releases = UpdateConfiguration.releases {
                Button("Open Releases") {
                    model.later()
                    openURL(releases)
                }
                .buttonStyle(UpdateProminentButtonStyle())
            }
        }
    }

    private func message(
        symbolName          : String,
        title               : String,
        detail              : String,
        @ViewBuilder buttons: () -> some View = { EmptyView() }
    ) -> some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            Image(systemName: symbolName)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color(theme.accentColorName).legible(in: colorScheme, on: theme))
                .frame(width: 48, height: 48)
                .background(Color(theme.accentColorName).opacity(0.14), in: Circle())
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(SettingsInk.quiet)
                .multilineTextAlignment(.center)
                .lineLimit(5)
                .help(detail)
            Spacer(minLength: 0)
            HStack(spacing: 8, content: buttons)
        }
        .frame(maxWidth: .infinity)
        .transition(change)
    }

    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.primary)
    }
}
#endif
