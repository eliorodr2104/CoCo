import SwiftUI

/// Filters the sidebar's projects and threads by title. A field like onboarding's, without its label;
/// Escape empties it.
struct SidebarSearchBar: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.control)

    @Binding
    var query: String

    var focusRequest: Int = 0

    @Environment(\.cocoTheme)
    private var theme

    @FocusState
    private var isFocused: Bool

    var body: some View {
        HStack(spacing: SidebarMetrics.railGap) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: SidebarMetrics.rail)
                .accessibilityHidden(true)

            TextField("Search chats", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($isFocused)
                .onChange(of: focusRequest) {
                    isFocused = true
                }
                #if os(macOS)
                .focusEffectDisabled()
                .onExitCommand {
                    if query.isEmpty {
                        isFocused = false
                    } else {
                        query = ""
                    }
                }
                #endif
                .accessibilityLabel("Search chats")

            if !query.isEmpty {
                Button("Clear Search", systemImage: "xmark.circle.fill") {
                    query = ""
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: SidebarMetrics.rail)
            }
        }
        .padding(.horizontal, SidebarMetrics.rowPadding)
        .frame(height: SidebarMetrics.controlHeight)
        .background(Color.primary.opacity(0.05), in: Self.shape)
        .overlay {
            Self.shape
                .strokeBorder(
                    isFocused ? Color(theme.accentColorName) : Color.primary.opacity(0.10),
                    lineWidth: isFocused ? 1.5 : 1
                )
                .allowsHitTesting(false)
        }
        .contentShape(Self.shape)
        .onTapGesture {
            isFocused = true
        }
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}
