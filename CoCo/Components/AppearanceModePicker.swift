#if os(macOS)
import AppKit
import SwiftUI

/// System, Dark or Light. Choosing one opens the new appearance as a circle from where it was
/// clicked, or from the control itself when it was chosen with the keyboard.
struct AppearanceModePicker: View {

    enum Style {
        case menu
        case segmented
    }

    let title     : String
    let selection : OnboardingViewModel.AppearanceChoice
    let transition: AppearanceTransition
    var style     : Style = .menu
    let onChange  : (OnboardingViewModel.AppearanceChoice) -> Void

    @State
    private var frame: CGRect = .zero

    var body: some View {
        Group {
            switch style {
            case .menu:
                // A pop-up button retitles itself as soon as an item is picked, before the change
                // is covered, and is set back a moment later. This label only follows `selection`.
                Menu {
                    Picker(
                        title,
                        selection: Binding(
                            get: { selection },
                            set: { choose($0) }
                        )
                    ) {
                        options
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    menuLabel
                }
                // The borderless style would hand the label to AppKit and lose its background.
                .menuStyle(.button)
                .buttonStyle(SteadyButtonStyle())
                .menuIndicator(.hidden)
                // A switch style from around it, as in Settings, would leave the menu's items blank.
                .toggleStyle(.automatic)
                .fixedSize()
                .accessibilityLabel(title)
                .accessibilityValue(selection.title)
                .transaction { $0.animation = nil }

            case .segmented:
                SettingsSegmented(
                    title    : title,
                    values   : OnboardingViewModel.AppearanceChoice.allCases,
                    label    : \.title,
                    selection: Binding(
                        get: { selection },
                        set: { choose($0) }
                    )
                )
            }
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { newFrame in
            frame = newFrame
        }
        .task {
            await transition.prepare()
        }
    }

    private var options: some View {
        ForEach(OnboardingViewModel.AppearanceChoice.allCases) { choice in
            Text(choice.title).tag(choice)
        }
    }

    /// Matches `OnboardingFontMenu`, which sits under it.
    private var menuLabel: some View {
        HStack(spacing: 6) {
            Text(selection.title)
                .font(.system(size: 13))
                .foregroundStyle(Color.primary)

            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.secondary)
        }
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(
            Color.primary.opacity(0.08),
            in: CoCoRadii.shape(CoCoRadii.mini)
        )
        .contentShape(CoCoRadii.shape(CoCoRadii.mini))
    }

    private func choose(_ choice: OnboardingViewModel.AppearanceChoice) {
        guard choice != selection else { return }
        transition.run(from: origin) {
            onChange(choice)
        }
    }

    /// In screen coordinates.
    private var origin: CGPoint {
        let application = NSApplication.shared
        let isClick = switch application.currentEvent?.type {
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged: true
        default: false
        }
        guard !isClick, let window = application.keyWindow, let content = window.contentView else {
            return NSEvent.mouseLocation
        }
        let center = CGPoint(
            x: frame.midX,
            y: content.isFlipped ? frame.midY : content.bounds.height - frame.midY
        )
        return window.convertPoint(toScreen: content.convert(center, to: nil))
    }
}
#endif
