#if os(macOS)
import SwiftUI

/// A docked terminal in `Details`, under one line that says where its shell is, or how it ended. Being shown is what
/// starts the shell, so this is made only for the tab that is looked at.
struct InspectorTerminalPane: View {

    private static let foot: CGFloat = 10
    /// How long the room has to stay as it is before the terminal takes it.
    private static let calm : Duration = .milliseconds(120)

    let session: any TerminalSessionProtocol
    /// Nil when it can not be closed from here.
    let onClose: (() -> Void)?

    @State
    private var room = CGSize.zero

    /// The size the terminal has. It wraps its whole scrollback anew for each width, so it is given only those the
    /// column comes to rest at, not every one on the way.
    @State
    private var fitted: CGSize?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        VStack(spacing: 6) {
            status
                .padding(.horizontal, ChangeTree.margin)

            Color.clear
                .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
                .overlay(alignment: .topLeading) {
                    if let fitted {
                        TerminalHostView(session: session)
                            .frame(width: fitted.width, height: fitted.height)
                            .onAppear { session.startIfNeeded() }
                    }
                }
                .clipped()
                .padding(.leading, ChangeTree.margin)
                .padding(.bottom, Self.foot)
        }
        .onAppear(perform: paint)
        .onChange(of: theme, paint)
        .onChange(of: colorScheme, paint)
        .task(id: room) {
            // A column that is closed, or still opening, is narrower than it can be made.
            guard room.width >= ChatInspector.minimumWidth - ChangeTree.margin, room.height >= 1 else { return }

            if fitted != nil {
                try? await Task.sleep(for: Self.calm)
                guard !Task.isCancelled else { return }
            }
            fitted = room
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Terminal")
    }

    private var status: some View {
        HStack(spacing: 8) {
            if session.hasExited {
                Text(TerminalStatusMark.words(for: session.state))
                    .truncationMode(.tail)
                    .help(TerminalStatusMark.words(for: session.state))
            } else {
                let path = session.cwd.path(percentEncoded: false)
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .truncationMode(.head)
                    .help(path)
            }
            Spacer(minLength: 8)
            if case .running = session.state {
                Button("Interrupt", action: session.sendInterrupt)
                    .disabled(!session.isInteractive)
                    .help("Interrupt what is running (⌃C)")
            } else if session.hasExited, let onClose {
                Button("Close", action: onClose)
                    .help("Close this terminal")
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        // As high with a button as without.
        .frame(height: 22)
    }

    private func paint() {
        session.applyTheme(theme, appearance: colorScheme)
    }
}
#endif
