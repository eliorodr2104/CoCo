/// A little Swift for the preview in Appearance.
nonisolated enum EditorSample {

    static let name = "GreetingView.swift"

    /// Each of the editor's settings shows in it: signs a font can join, steps of indentation, and a line longer than the
    /// card it is in.
    static func code(indentedBy step: String) -> String {
        source.replacing("    ", with: step)
    }

    /// Short enough for all of it to be in the card, no line wrapped.
    static func reply(indentedBy step: String) -> String {
        """
        func greeting(for name: String?) -> String {
        \(step)guard let name, name != "" else { return "Hello!" }
        \(step)return "Hello, \\(name)!"
        }
        """
    }

    private static let source = #"""
    import SwiftUI

    struct GreetingView: View {
        // This line is longer than the preview is wide: with soft wrap it goes on below, and without it past the edge.
        let names: [String]

        func title(for names: [String]) -> String? {
            guard names.count >= 1, names[0] != "" else { return nil }
            return names.count == 1 ? "Hello, \(names[0])!" : "Hello, everyone!"
        }

        var body: some View {
            Text(title(for: names) ?? "Nobody here yet")
                .font(.title)
        }
    }
    """#
}
