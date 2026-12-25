#if os(macOS)
import SwiftUI

/// The composer's own list of commands under a draft that begins with a slash. The highlight goes down the list by itself
/// until the pointer comes, and a click puts the command in the draft.
struct CommandsPreview: View {

    private static let commands = [
        AgentCommand(name: "review", detail: "Read the open changes and say what is wrong", hint: "[branch]"),
        AgentCommand(name: "resume", detail: "Go on with an earlier session"),
        AgentCommand(name: "release-notes", detail: "Write what changed since the last tag"),
        AgentCommand(name: "refactor:extract", detail: "Move a type into a file of its own", hint: "<type>"),
    ].compactMap(\.self)

    @State
    private var menu = ComposerCommandMenu()

    @State
    private var chosen: AgentCommand?

    @State
    private var isHovered = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.appearsActive)
    private var appearsActive

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let moves = appearsActive && !reducesMotion && !isHovered

        VStack(alignment: .leading, spacing: 12) {
            ComposerCommandPopover(menu: menu, maxWidth: HighlightPreview.size.width, maxHeight: .infinity) { chosen = $0 }
                // The highlight, not the list's own margin, is in line with the words below.
                .padding(.leading, -6)
                .onHover { isHovered = $0 }

            draft
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onAppear {
            menu.offer(Self.commands)
            menu.follow("/re")
        }
        .task(id: moves) {
            guard moves else { return }

            while true {
                do { try await Task.sleep(for: .seconds(1.1)) } catch { return }
                // Pointed at and not pressed: VoiceOver would read each one out.
                menu.point(at: (menu.highlighted + 1) % Self.commands.count)
            }
        }
    }

    private var draft: some View {
        HStack(spacing: 6) {
            Text(verbatim: chosen.map { "/\($0.name)" } ?? "/re")
                .font(.system(size: 14, weight: chosen == nil ? .regular : .medium))
                .foregroundStyle(chosen == nil ? .primary : UpdateInk.accent(in: colorScheme, on: theme))
                .contentTransition(.opacity)
            if let hint = chosen?.hint {
                Text(verbatim: hint)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(SettingsInk.quiet)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(width: 388, height: 40)
        .background(Color.primary.opacity(0.05), in: Capsule())
        .animation(.easeOut(duration: 0.15), value: chosen)
    }
}
#endif
