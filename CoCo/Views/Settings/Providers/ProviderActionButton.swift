#if os(macOS)
import SwiftUI

/// A button that turns while what it asked for is under way. It keeps its width, so nothing beside it moves.
struct ProviderActionButton: View {

    let title : String
    let isBusy: Bool
    /// For the one thing there is to do next.
    var isProminent = false
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        if isProminent {
            button.buttonStyle(.borderedProminent)
        } else {
            button
        }
    }

    private var button: some View {
        Button(action: action) {
            Text(title)
                .opacity(isBusy ? 0 : 1)
                .overlay {
                    if isBusy {
                        ProgressView()
                            .controlSize(.mini)
                            .transition(.opacity)
                    }
                }
        }
        .fixedSize()
        .disabled(isBusy)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.18), value: isBusy)
        .accessibilityLabel(title)
        .accessibilityValue(isBusy ? "In progress" : "")
    }
}
#endif
