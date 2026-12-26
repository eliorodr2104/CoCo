#if os(macOS)
import SwiftUI

/// A button in words, for what a symbol alone would not make clear. It turns while what it asked for is under way, and
/// keeps its width, so nothing beside it moves.
struct ProviderActionButton: View {

    let title : String
    let symbol: String
    let isBusy: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 4)
                .opacity(isBusy ? 0 : 1)
                .overlay {
                    if isBusy {
                        ProgressView()
                            .controlSize(.mini)
                            .transition(.opacity)
                    }
                }
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .fixedSize()
        .disabled(isBusy)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.18), value: isBusy)
        .accessibilityLabel(title)
        .accessibilityValue(isBusy ? "In progress" : "")
    }
}
#endif
