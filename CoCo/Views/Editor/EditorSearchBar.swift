#if os(macOS)
import SwiftUI

/// Finds words in the file under it, and puts others in their place where the file can be written.
struct EditorSearchBar: View {

    private enum Field: Hashable {

        case words
        case replacement
    }

    @Bindable
    var search: EditorSearch

    @FocusState
    private var focus: Field?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// Follows the search, so that what is under the bar moves along with it whoever asked for the other words.
    @State
    private var showsReplacement = false

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                words
                HStack(spacing: 2) {
                    Group {
                        glyph("chevron.up", "Previous place", help: "Previous (⇧⌘G)", action: search.previous)
                        glyph("chevron.down", "Next place", help: "Next (⌘G)", action: search.next)
                    }
                    .disabled(search.places.isEmpty)
                    if search.canReplace {
                        option("Replace", help: "Put other words in their place (⌥⌘F)", isOn: $search.replaces) {
                            Image(systemName: "arrow.left.arrow.right")
                        }
                    }
                    glyph("xmark", "Close the search", help: "Close (Esc)", action: search.close)
                }
                .gridColumnAlignment(.leading)
            }
            if showsReplacement {
                GridRow {
                    replacement
                    HStack(spacing: 6) {
                        Button("Replace", action: search.replace)
                            .help("Replace this one, and go to the next")
                        Button("All") { Task { await search.replaceAll() } }
                            .help("Replace all of them")
                            .accessibilityLabel("Replace all")
                    }
                    .buttonStyle(EditorSearchButtonStyle(isBordered: true))
                    .fixedSize()
                    .disabled(search.places.isEmpty)
                }
                .transition(.opacity)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 8)
        // The other words are not over the text while the bar grows and shrinks.
        .clipped()
        .onExitCommand(perform: search.close)
        .onChange(of: search.replaces && search.canReplace, initial: true) { old, new in
            // As it opens there is nothing to grow from.
            withAnimation(old == new || reducesMotion ? nil : .smooth(duration: 0.22)) { showsReplacement = new }
            if !new, focus == .replacement { focus = .words }
        }
        .onChange(of: search.wantsKeyboard, initial: true) {
            guard search.wantsKeyboard else { return }

            search.wantsKeyboard = false
            focus = .words
        }
        .onChange(of: focus) { search.hasKeyboard = focus != nil }
        .onDisappear { search.hasKeyboard = false }
        .onChange(of: status) {
            if !status.isEmpty { AccessibilityNotification.Announcement(status).post() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Search in the file")
    }

    /// How many there are, and which of them this is.
    private var status: String {
        let count = search.places.count
        return if search.query.words.isEmpty {
            ""
        } else if search.isUnreadable {
            "Not a pattern"
        } else if let current = search.current {
            "\(current + 1) of \(count)"
        } else if count > 0 {
            "\(count) found"
        } else {
            search.isLooking ? "" : "Not found"
        }
    }

    private var words: some View {
        field(symbol: "magnifyingglass") {
            TextField("Find", text: $search.query.words)
                .focused($focus, equals: .words)
                .onSubmit {
                    let isBack = NSApplication.shared.currentEvent?.modifierFlags.contains(.shift) == true
                    if isBack { search.previous() } else { search.next() }
                }
            Text(status)
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .fixedSize()
                .animation(reducesMotion ? nil : .smooth(duration: 0.18), value: status)
            HStack(spacing: 2) {
                option("Match case", isOn: $search.query.matchesCase) { Text("Aa") }
                option("Regular expression", isOn: $search.query.isPattern) { Text(".*") }
            }
        }
    }

    private var replacement: some View {
        field(symbol: "pencil") {
            TextField("Replace with", text: $search.replacement)
                .focused($focus, equals: .replacement)
                .onSubmit(search.replace)
        }
    }

    private func field(symbol: String, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 14)
                .accessibilityHidden(true)
            content()
        }
        .textFieldStyle(.plain)
        .autocorrectionDisabled()
        .font(.system(size: 12.5))
        .lineLimit(1)
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(height: 28)
        .background(.quaternary.opacity(0.6), in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(Color.primary.opacity(0.08))
                .allowsHitTesting(false)
        }
    }

    private func glyph(_ symbol: String, _ label: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(EditorSearchButtonStyle())
            .help(help)
            .accessibilityLabel(label)
    }

    /// A small switch that shows it is on by its color.
    private func option(
        _ name : String,
        help   : String? = nil,
        isOn   : Binding<Bool>,
        @ViewBuilder label: () -> some View
    ) -> some View {
        Toggle(isOn: isOn, label: label)
            .toggleStyle(.button)
            .buttonStyle(EditorSearchButtonStyle(isOn: isOn.wrappedValue))
            .help(help ?? name)
            .accessibilityLabel(name)
    }
}
#endif
