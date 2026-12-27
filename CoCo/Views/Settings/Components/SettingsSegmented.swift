import SwiftUI

/// A few choices side by side, with a capsule that slides under the chosen one. As tall as the system's small controls,
/// unless it is told to be taller.
struct SettingsSegmented<Value: Hashable>: View {

    let title : String
    let values: [Value]
    let label : (Value) -> String

    @Binding
    var selection: Value

    /// Of the capsule.
    var height  : CGFloat = 20
    var textSize: CGFloat = 12
    /// Whether they lie in a well of their own. Not on glass, which is one already.
    var hasTrack: Bool = true

    /// The one under the pointer, chosen or not.
    @State
    private var hovered: Value?

    @Namespace
    private var capsule

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.isEnabled)
    private var isEnabled

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(values, id: \.self) { value in
                let isLit = isEnabled && Self.isLit(value, hovered: hovered, selection: selection)

                Button {
                    selection = value
                } label: {
                    Text(label(value))
                        .font(.system(size: textSize))
                        .foregroundStyle(value == selection || isLit ? Color.primary : SettingsInk.quiet)
                        .lineLimit(1)
                        .padding(.horizontal, 11)
                        .frame(height: height)
                        .background {
                            Capsule()
                                .fill(Color.primary.opacity(isLit ? SettingsInk.hover : 0))
                            if value == selection {
                                Capsule()
                                    .fill(SettingsInk.thumb(in: colorScheme))
                                    .shadow(color: .black.opacity(0.12), radius: 0.5, y: 0.5)
                                    .matchedGeometryEffect(id: "chosen", in: capsule)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(SteadyButtonStyle())
                .focusable(false)
                .onHover { isOver in
                    if isOver {
                        hovered = value
                    } else if hovered == value {
                        hovered = nil
                    }
                }
            }
        }
        .padding(2)
        .background(Color.primary.opacity(hasTrack ? SettingsInk.track : 0), in: Capsule())
        .fixedSize()
        .opacity(isEnabled ? 1 : 0.5)
        .animation(reducesMotion ? nil : .spring(duration: 0.28, bounce: 0.12), value: selection)
        .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        .contentShape(.focusEffect, Capsule())
        .focusable(interactions: .activate)
        #if os(macOS)
        .onMoveCommand { direction in
            switch direction {
            case .left:  selection = Self.neighbour(of: selection, in: values, by: -1)
            case .right: selection = Self.neighbour(of: selection, in: values, by: 1)
            default:     break
            }
        }
        #endif
        // To assistive technologies it is the system's own.
        .accessibilityRepresentation {
            Picker(title, selection: $selection) {
                ForEach(values, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    /// Whether the pointer lights it. The chosen one has its capsule already.
    static func isLit(
        _ value  : Value,
        hovered  : Value?,
        selection: Value
    ) -> Bool {
        value == hovered && value != selection
    }

    /// The one beside it, and itself at the ends.
    static func neighbour(
        of value : Value,
        in values: [Value],
        by step  : Int
    ) -> Value {
        guard let index = values.firstIndex(of: value), values.indices.contains(index + step) else { return value }

        return values[index + step]
    }
}

#Preview("Segmented · Dark") {
    @Previewable @State var choice = "Unified"

    SettingsSegmented(title: "Layout", values: ["Unified", "Side by side"], label: \.self, selection: $choice)
        .padding(40)
        .preferredColorScheme(.dark)
}
