#if os(macOS)
import SwiftUI

/// A number of points, to be typed or taken up and down. What is typed counts as soon as it is one that can be.
struct SettingsStepper: View {

    let title: String
    let range: ClosedRange<Int>

    @Binding
    var value: Int

    @State
    private var draft = ""

    @FocusState
    private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            TextField(title, text: $draft)
                .textFieldStyle(.roundedBorder)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(width: 44)
                .focused($isFocused)
                .onChange(of: draft) {
                    if let typed = Self.number(in: draft), range.contains(typed), typed != value { value = typed }
                }
                .onSubmit(commit)
                .onChange(of: isFocused) { if !isFocused { commit() } }
            Text("pt")
                .foregroundStyle(SettingsInk.quiet)
                .accessibilityHidden(true)
            Stepper(title, value: $value, in: range)
        }
        .labelsHidden()
        .onChange(of: value, initial: true) {
            if Self.number(in: draft) != value { draft = String(value) }
        }
    }

    private func commit() {
        value = Self.settled(draft, from: value, in: range)
        draft = String(value)
    }

    private static func number(in text: String) -> Int? {
        Int(text.trimmingCharacters(in: .whitespaces))
    }

    /// What a finished entry comes to: the nearest there can be, or what there was when it is no number.
    static func settled(
        _ text : String,
        from old: Int,
        in range: ClosedRange<Int>
    ) -> Int {
        number(in: text).map { min(max($0, range.lowerBound), range.upperBound) } ?? old
    }
}
#endif
