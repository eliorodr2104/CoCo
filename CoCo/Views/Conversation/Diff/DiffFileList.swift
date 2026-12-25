#if os(macOS)
import SwiftUI

/// Every file of a comparison under the one before, on the diff's glass, one of them with its lines open.
struct DiffFileList: View {

    let changes   : GitChangesViewModel
    let comparison: GitComparison
    /// The file whose lines are there.
    let opened    : String?
    /// The same one, when they are put away.
    let closed    : String?
    let isShown   : Bool
    let pieces    : PieceFlight
    let onPress   : (GitFileChange) -> Void

    /// Under the last file.
    private static let foot: CGFloat = 20

    /// The file that is open and how high it is with its lines, once they are laid out.
    @State
    private var openedFile: (path: String, height: CGFloat)?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let files = changes.files(of: comparison)

        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(files.enumerated()), id: \.element.path) { index, file in
                        DiffFileSection(
                            changes   : changes,
                            comparison: comparison,
                            file      : file,
                            isOpen    : file.path == opened && file.path != closed,
                            isShown   : isShown,
                            pieces    : pieces,
                            onPress   : { onPress(file) }
                        )
                        .modifier(AssembledPart(order: index + 1, isShown: isShown))
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                            if file.path == opened { openedFile = (file.path, height) }
                        }
                    }
                }
                .padding(.bottom, Self.foot)
                .frame(height: height(of: files), alignment: .top)
                .animation(animation, value: opened)
                .background(alignment: .top) { mark(in: files) }
            }
            .scrollBounceBehavior(.basedOnSize)
            // To the file, which is made only then when it is out of sight, and again once its lines have their room: the
            // stack holds on to what was in sight, whatever opens over it.
            .onChange(of: [opened, openedFile?.path]) {
                guard comparison == changes.comparison else { return }

                withAnimation(animation) { scroll.scrollTo(Mark.opened, anchor: .top) }
            }
            .task {
                // One that has only just come does not scroll yet. It is still out of focus as it does.
                try? await Task.sleep(for: .milliseconds(30))
                scroll.scrollTo(Mark.opened, anchor: .top)
            }
        }
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 22)
            }
        }
        // All at once: a blur for each file would be drawn again at every frame.
        .blur(radius: isShown || reducesMotion ? 0 : 7)
        .animation(.smooth(duration: 0.38), value: isShown)
        .overlay {
            if files.isEmpty, let note = changes.emptyNote(of: comparison) {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(DiffCardContent.inset)
            }
        }
    }

    /// Known as soon as the lines are there. The stack itself takes the files it did not make yet to be as high as those
    /// it did, and with one of thousands of lines it would scroll far past its end.
    private func height(of files: [GitFileChange]) -> CGFloat? {
        guard let openedFile, openedFile.path == opened, files.contains(where: { $0.path == opened }) else { return nil }

        return CGFloat(files.count - 1) * DiffFileSection.headHeight + openedFile.height + Self.foot
    }

    private var animation: Animation? { reducesMotion || !isShown ? nil : SectionTransition.animation }

    private enum Mark {
        case opened
    }

    /// Where the open file begins: every one over it is only its name. The lazy stack, asked for the file itself, would
    /// guess from the height of the ones it has made, and go past its own end.
    private func mark(in files: [GitFileChange]) -> some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: CGFloat(files.firstIndex { $0.path == opened } ?? 0) * DiffFileSection.headHeight)
            Color.clear
                .frame(height: 1)
                .id(Mark.opened)
        }
    }
}
#endif
