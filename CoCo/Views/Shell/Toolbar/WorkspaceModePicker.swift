#if os(macOS)
import SwiftUI

/// Compact icon-only switcher for what the window shows: the chat, or the project's files with the chat beside them.
struct WorkspaceModePicker: View {

    /// Exact width reserved in the toolbar and subtracted from the chat title's available room.
    static let width: CGFloat = 68

    private static let segmentWidth: CGFloat = 31
    private static let segmentHeight: CGFloat = InspectorToolbarPose.side - 6
    private static let inset: CGFloat = 3

    let model: ShellModel

    @State
    private var hovered: WorkspaceMode?

    @Namespace
    private var capsule

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// The agent asked something, and what it asked is not on screen.
    private var isAwaited: Bool {
        !model.isChatShown && model.conversation.composer.isAwaitingPermission
    }

    private var selection: Binding<WorkspaceMode> {
        Binding(get: { model.editor.mode }, set: model.go)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(WorkspaceMode.allCases, id: \.self) { mode in
                let isSelected = model.editor.mode == mode
                let isLit = SettingsSegmented.isLit(mode, hovered: hovered, selection: model.editor.mode)

                Button {
                    model.go(to: mode)
                } label: {
                    Image(systemName: mode.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isSelected || isLit ? Color.primary : SettingsInk.quiet)
                        .frame(width: Self.segmentWidth, height: Self.segmentHeight)
                        .background {
                            Capsule()
                                .fill(Color.primary.opacity(isLit ? SettingsInk.hover : 0))
                            if isSelected {
                                Capsule()
                                    .fill(SettingsInk.thumb(in: colorScheme))
                                    .shadow(color: .black.opacity(0.12), radius: 0.5, y: 0.5)
                                    .matchedGeometryEffect(id: "chosen", in: capsule)
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            if mode == .chat && isAwaited {
                                Circle()
                                    .fill(.orange)
                                    .frame(width: 7, height: 7)
                                    .offset(x: -3, y: 3)
                                    .transition(.scale.combined(with: .opacity))
                                    .accessibilityLabel("The agent waits for your answer")
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(SteadyButtonStyle())
                .focusable(false)
                .help(mode == .chat && isAwaited ? "\(mode.title) (⌘⇧E): waiting for your answer" : "\(mode.title) (⌘⇧E)")
                .onHover { isOver in
                    if isOver {
                        hovered = mode
                    } else if hovered == mode {
                        hovered = nil
                    }
                }
            }
        }
        .padding(Self.inset)
        .fixedSize()
        .liquidGlassSurface(in: Capsule())
        .animation(reducesMotion ? nil : .spring(duration: 0.28, bounce: 0.12), value: model.editor.mode)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.16), value: isAwaited)
        .contentShape(.focusEffect, Capsule())
        .focusable(interactions: .activate)
        .onMoveCommand { direction in
            switch direction {
            case .left:  model.go(to: SettingsSegmented.neighbour(of: model.editor.mode, in: WorkspaceMode.allCases, by: -1))
            case .right: model.go(to: SettingsSegmented.neighbour(of: model.editor.mode, in: WorkspaceMode.allCases, by: 1))
            default:     break
            }
        }
        .accessibilityRepresentation {
            Picker("Workspace", selection: selection) {
                ForEach(WorkspaceMode.allCases, id: \.self) { mode in
                    Label(mode.title, systemImage: mode.symbol).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}
#endif
