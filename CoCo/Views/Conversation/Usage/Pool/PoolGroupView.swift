#if os(macOS)
import SwiftUI

/// The accounts of one provider: closed, one line with what they have left together; open, a bar for each limit with a
/// part for each account. Pointing at an account marks it in all of them.
struct PoolGroupView: View {

    let group    : PoolGroup
    let now      : Date
    /// In a narrow place, where fewer names have room side by side.
    let isCompact: Bool

    @State
    private var isOpen: Bool

    /// The account that is pointed at.
    @State
    private var selection: String?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    init(
        group    : PoolGroup,
        now      : Date,
        isCompact: Bool = false,
        isOpen   : Bool
    ) {
        self.group     = group
        self.now       = now
        self.isCompact = isCompact
        _isOpen        = State(initialValue: isOpen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if isOpen {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(group.windows) { window in
                        PoolWindowBar(group: group.title, window: window, now: now, perLine: perLine, selection: $selection)
                    }
                    // They still say who is there, and why there is no figure.
                    if group.windows.isEmpty {
                        PoolSegments(title: group.title, segments: group.accounts, perLine: perLine, selection: $selection)
                    }
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var perLine: Int { isCompact ? 3 : 4 }

    private var header: some View {
        Button {
            withAnimation(reducesMotion ? nil : .smooth(duration: 0.3)) { isOpen.toggle() }
        } label: {
            HStack(spacing: 9) {
                icon
                    .frame(width: 16, height: 16)
                HStack(spacing: 9) {
                    Text(group.title)
                        .font(.system(size: 13, weight: .medium))
                    SettingsStatusDot(color: color)
                }
                .fixedSize()
                // For the bars of closed groups to begin in one line.
                .frame(minWidth: 72, alignment: .leading)
                if isOpen {
                    Spacer(minLength: 8)
                } else {
                    NeonSegmentedBar(title: group.title, segments: [group.whole], selection: .constant(nil), height: 6)
                        .padding(.leading, 6)
                        // The whole line is one button.
                        .allowsHitTesting(false)
                        .disabled(true)
                        .transition(.opacity)
                    Text(group.summary)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .fixedSize()
                        .frame(minWidth: 60, alignment: .trailing)
                        .transition(.opacity)
                }
                SettingsChevron(isOpen: isOpen)
            }
            .frame(height: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(SteadyButtonStyle())
        .contentShape(.focusEffect, CoCoRadii.shape(CoCoRadii.mini).inset(by: -4))
        .help(isOpen ? "" : group.words)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(group.title), \(group.words)")
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isOpen.toggle() }
    }

    @ViewBuilder
    private var icon: some View {
        if let provider = group.provider {
            ProviderIcon(provider: provider, size: 15, showsBadge: false)
        } else {
            Image(systemName: "circle.hexagongrid")
                .font(.system(size: 13, weight: .medium))
        }
    }

    private var color: Color? {
        switch group.health {
        case .good:    .green
        case .mixed:   .orange
        case .out:     .red
        case .unknown: nil
        }
    }
}
#endif
