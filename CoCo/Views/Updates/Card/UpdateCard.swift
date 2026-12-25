#if os(macOS)
import SwiftUI

/// What the toolbar's badge opens: the new version, its download, and the restart it ends in. From the download on the
/// circle, the words and the buttons keep their places.
struct UpdateCard: View {

    private static let width : CGFloat = 300
    private static let inset : CGFloat = 20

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
                    symbolName: model.state == .checking ? "magnifyingglass" : "checkmark",
                    title     : model.state == .checking ? "Checking for updates…" : "You’re up to date",
                    detail    : "CoCo \(model.currentVersion) is what you have."
                )
            case .available(let version, let size):
                offer(of: version, size: size)
            case .downloading, .verifying, .readyToRestart:
                if let phase = UpdateMontagePhase(model.state) {
                    montage(phase)
                }
            case .failed(let text):
                failure(text)
            }
        }
        .frame(width: Self.width - 2 * Self.inset)
        .padding(Self.inset)
        .animation(.easeInOut(duration: reducesMotion ? 0.12 : 0.28), value: scene)
    }

    // MARK: The new version

    private func offer(of version: String, size: Int64?) -> some View {
        VStack(spacing: 22) {
            UpdateVersionChange(old: model.currentVersion, new: version, size: size)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            footer {
                Button("Later", action: model.later)
                    .buttonStyle(UpdateButtonStyle(isQuiet: true, isWide: true))
                Button("Update", action: model.update)
                    .buttonStyle(UpdateButtonStyle(isWide: true))
            }
        }
        .transition(.opacity)
    }

    private func footer(@ViewBuilder _ buttons: () -> some View) -> some View {
        HStack(spacing: 10, content: buttons)
    }

    // MARK: The download

    private func montage(_ phase: UpdateMontagePhase) -> some View {
        VStack(spacing: 0) {
            UpdateMontage(phase: phase)
                .frame(width: UpdateMontageView.side, height: UpdateMontageView.side)
                .overlay { emblem(phase) }
                .padding(.top, 6)

            ZStack { words(phase) }
                .frame(height: 38)
                .padding(.top, 16)

            footer {
                switch phase {
                case .downloading:
                    Button("Cancel", action: model.cancel)
                        .buttonStyle(UpdateButtonStyle(isQuiet: true, isWide: true))
                case .verifying, .ready:
                    Button("Later", action: model.later)
                        .buttonStyle(UpdateButtonStyle(isQuiet: true, isWide: true))
                        .help("It is installed when you quit CoCo")
                    if case .ready = phase {
                        Button("Restart") {
                            Task { await model.restart() }
                        }
                        .buttonStyle(UpdateButtonStyle(isWide: true))
                        .disabled(model.isRestarting)
                        .transition(reducesMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.8, anchor: .trailing)))
                    }
                }
            }
            .padding(.top, 18)
        }
        .animation(reducesMotion ? .easeInOut(duration: 0.12) : .spring(duration: 0.45, bounce: 0.12), value: stage(phase))
        .transition(.opacity)
    }

    /// Goes up as the download goes on, and not with each piece of it.
    private func stage(_ phase: UpdateMontagePhase) -> Int {
        switch phase {
        case .downloading: 0
        case .verifying:   1
        case .ready:       2
        }
    }

    /// How much there is, then what became of it.
    private func emblem(_ phase: UpdateMontagePhase) -> some View {
        ZStack {
            if let name = phase.symbolName {
                UpdateSymbol(
                    name : name,
                    color: phase == .verifying ? UpdateInk.amber(in: colorScheme) : UpdateInk.accent(in: colorScheme, on: theme)
                )
                .font(.system(size: 44, weight: .semibold))
                .transition(.opacity)
                .accessibilityHidden(true)
            } else if case .downloading(let progress?) = phase {
                Text(UpdateWording.percent(progress))
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                    .transition(.opacity)
            } else {
                Image(systemName: "arrow.down")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(UpdateInk.accent(in: colorScheme, on: theme))
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
    }

    private func words(_ phase: UpdateMontagePhase) -> some View {
        VStack(spacing: 3) {
            Group {
                switch phase {
                case .downloading:          Text(downloaded).monospacedDigit()
                case .verifying:            Text("Verifying signature")
                case .ready(let version):   Text(version.isEmpty ? "Ready" : "Ready · \(version)")
                }
            }
            .font(.system(size: 14, weight: .semibold))

            Group {
                switch phase {
                case .downloading:
                    // Its line stays, for nothing to jump when there is no speed to tell.
                    Text(model.downloadSpeed.map(UpdateWording.speed) ?? " ").monospacedDigit()
                case .verifying:
                    Text("Making sure it comes from CoCo")
                case .ready:
                    if let warning = model.restartWarning {
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(UpdateInk.amberWords(in: colorScheme, on: theme))
                    } else {
                        Text("Chats are saved first")
                    }
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(SettingsInk.quiet)
        }
        .lineLimit(1)
        .id(stage(phase))
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }

    private var downloaded: String {
        guard case .downloading(_, let received, let total) = model.state else { return "" }

        return UpdateWording.received(received, of: total)
    }

    // MARK: The rest

    private func failure(_ text: String) -> some View {
        message(symbolName: "exclamationmark", title: "The update didn’t go through", detail: text) {
            Button("Later", action: model.later)
                .buttonStyle(UpdateButtonStyle(isQuiet: true, isWide: true))
            if model.problem == nil {
                Button("Try Again") { model.check() }
                    .buttonStyle(UpdateButtonStyle(isWide: true))
            } else if let releases = UpdateConfiguration.releases {
                Button("Open Releases") {
                    model.later()
                    openURL(releases)
                }
                .buttonStyle(UpdateButtonStyle(isWide: true))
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
            Image(systemName: symbolName)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(UpdateInk.accent(in: colorScheme, on: theme))
                .frame(width: 48, height: 48)
                .background(Color(theme.accentColorName).opacity(0.14), in: Circle())
                .padding(.vertical, 4)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(SettingsInk.quiet)
                .multilineTextAlignment(.center)
                .lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
                .help(detail)
            footer(buttons)
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .transition(.opacity)
    }
}
#endif
