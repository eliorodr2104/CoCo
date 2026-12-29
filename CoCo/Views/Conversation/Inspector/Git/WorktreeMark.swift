#if os(macOS)
import SwiftUI

/// How a worktree stands, as a sign and a word in a colour of its own, to be told apart without being read.
struct WorktreeMark: View {

    enum Kind: CaseIterable {
        case clean
        case locked
        case missing
        case unreadable
    }

    let kind: Kind

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
            Text(words)
                .fontWeight(.medium)
        }
        .foregroundStyle(kind.color(in: colorScheme))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }

    private var symbol: String {
        switch kind {
        case .clean:                "checkmark"
        case .locked:               "lock.fill"
        case .missing, .unreadable: "exclamationmark.triangle.fill"
        }
    }

    private var words: String {
        switch kind {
        case .clean:      "Clean"
        case .locked:     "Locked"
        case .missing:    "Folder missing"
        case .unreadable: "Can’t be read"
        }
    }
}

extension WorktreeMark.Kind {

    /// At least 4.5 to 1 on the ground of every theme: the system's colours are not, for words this small.
    func color(in colorScheme: ColorScheme) -> Color {
        let color: Color = switch self {
        case .clean:                .green
        case .locked:               .orange
        case .missing, .unreadable: .red
        }
        return colorScheme == .light ? color.mix(with: .black, by: 0.37) : color.mix(with: .white, by: 0.12)
    }
}
#endif
