#if os(macOS)
import SwiftUI

/// Every file of a comparison under the one before, on the diff's glass, one of them with its lines open.
///
/// A file opens as another one closes, maybe over it, and the one that was pressed stays under the pointer. To scroll
/// along with that would not do: AppKit scrolls a frame ahead of what is laid out, or behind it, and the files would
/// shake. So nothing scrolls while they move. `shift` holds the files where they have to be, and once they are at rest
/// it goes at the same moment as the list scrolls by as much, which nobody sees.
struct DiffFileList: View {

    /// The lines of a file that is open, or that is closing.
    private struct Fold: Equatable {

        var room  : CGFloat
        var anchor = VerticalAlignment.top
    }

    /// A file that is made, and how many over it are not, up to the one before.
    private struct Row {

        let index  : Int
        let skipped: Int
        let file   : GitFileChange
    }

    /// Where the file that is open is among all of them.
    private struct Place: Equatable {

        let path : String?
        let index: Int?
    }

    /// What is only looked up as the files move: nobody is drawn again when it changes.
    private final class Sight {

        var offset  : CGFloat = 0
        var height  : CGFloat = 0
        /// How high the lines of each file that has them are.
        var lines   : [String: CGFloat] = [:]
        /// The file that was pressed, until it opens or closes.
        var pressed : String?
        /// Where the files were as they began to move; nil at rest.
        var before  : (layout: DiffFileLayout, shift: CGFloat)?
        var moves   = 0
        /// Whether they were ever at rest: they do not begin with a motion.
        var hasOpened = false
    }

    /// Made on both sides of the ones in sight, and by how many at a time. Each of them is laid out again as others are
    /// made, and those that a scroll brings in are there in the same frame, so there is no use for more.
    private static let margin = 3
    private static let step   = 2
    /// To go past more files than these is no way to show where they are.
    private static let farthest = 120

    let changes   : GitChangesViewModel
    let comparison: GitComparison
    /// The file that is to have its lines open.
    let opened    : String?
    /// The same one, when they are put away.
    let closed    : String?
    let isShown   : Bool
    let pieces    : PieceFlight
    let onPress   : (GitFileChange) -> Void

    /// The one that has them open. It goes on until those of the next are there, so that the list moves only once.
    @State
    private var open: String?

    @State
    private var folds: [String: Fold] = [:]

    /// The files in sight, and some around them.
    @State
    private var made = 0 ..< 24

    /// How far down the files are held as they move, and the room over them for when that is less than nothing.
    @State
    private var shift: CGFloat = 0

    @State
    private var lead: CGFloat = 0

    /// At least as high as this, as they move, for the list to stay where it is.
    @State
    private var least: CGFloat = 0

    @State
    private var position = ScrollPosition()

    @State
    private var sight = Sight()

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let files = changes.files(of: comparison)

        ScrollView {
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: lead)
                VStack(spacing: 0) {
                    ForEach(rows(of: files), id: \.file.path) { row in
                        section(row.file)
                            .modifier(AssembledPart(order: row.index + 1, isShown: isShown))
                            .padding(.top, CGFloat(row.skipped) * DiffFileLayout.head)
                    }
                }
                .padding(.top, shift)
            }
            // As high as they are: offered a height, the stack would ask each of them how much of it it could do with,
            // whenever another one is made.
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: max(layout(of: files, folds).height, least), alignment: .top)
        }
        .scrollPosition($position)
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: CGRect.self) { geometry in
            CGRect(origin: geometry.contentOffset, size: geometry.containerSize)
        } action: { _, seen in
            (sight.offset, sight.height) = (seen.minY, seen.height)
            look()
            settle()
        }
        .onChange(of: target) { settle() }
        // Read again, with another file over the one that is read: that one stays where it is.
        .onChange(of: Place(path: open, index: files.firstIndex { $0.path == open })) { old, new in
            guard old.path == new.path, let before = old.index, let after = new.index, sight.before == nil else { return }

            scroll(to: sight.offset + CGFloat(after - before) * DiffFileLayout.head)
        }
        .onChange(of: files.count) { look() }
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

    private func section(_ file: GitFileChange) -> some View {
        let fold = folds[file.path]

        return DiffFileSection(
            changes   : changes,
            comparison: comparison,
            file      : file,
            isOpen    : file.path == open,
            // Those of the file that is to open are made first, in no room at all, to know how much they take.
            room      : fold?.room ?? (file.path == target ? 0 : nil),
            anchor    : fold?.anchor ?? .top,
            isShown   : isShown,
            pieces    : pieces,
            onPress   : {
                sight.pressed = file.path
                onPress(file)
            },
            onLines   : { height in
                sight.lines[file.path] = height
                settle()
            }
        )
        .equatable()
    }

    private var target: String? { opened == closed ? nil : opened }

    /// The files in sight, and those that have lines wherever they are.
    private func rows(of files: [GitFileChange]) -> [Row] {
        let withLines = Set(folds.keys).union([target].compactMap(\.self))
        let places    = Set(made.clamped(to: files.indices)).union(withLines.compactMap { path in files.firstIndex { $0.path == path } })
        var next      = 0
        return places.sorted().map { index in
            defer { next = index + 1 }
            return Row(index: index, skipped: index - next, file: files[index])
        }
    }

    private func layout(of files: [GitFileChange], _ folds: [String: Fold]) -> DiffFileLayout {
        var layout = DiffFileLayout(count: files.count)
        for (path, fold) in folds {
            if let index = files.firstIndex(where: { $0.path == path }) { layout.rooms[index] = fold.room }
        }
        return layout
    }

    // MARK: - Motion

    /// Opens the file that is to be open once its lines are there, and closes the one that was.
    private func settle() {
        // One that goes out of sight stays as it is.
        guard comparison == changes.comparison, sight.height > 0 else { return }

        let target = target
        guard target != open else {
            if target == nil { sight.hasOpened = opened != nil }
            // At rest only: files on their way get all of their room as they arrive.
            if let target, sight.before == nil, let lines = sight.lines[target], folds[target]?.room != lines {
                folds[target] = Fold(room: lines)
            }
            return
        }

        if let target, sight.lines[target] == nil { return }
        move(to: target)
    }

    private func move(to target: String?) {
        let files  = changes.files(of: comparison)
        let place  = { (path: String?) in files.firstIndex { $0.path == path } }
        let start  = sight.offset - lead - shift
        let height = sight.height
        guard let anchor = place(target) ?? place(open) else {
            // Neither is among them any more.
            open  = target
            folds = [:]
            return
        }

        // What closes has its way only as far as it is seen: with all of thousands of lines nothing would seem to move,
        // and then everything at once.
        var from   = folds
        var before = layout(of: files, folds)
        if let open, let index = place(open), let fold = folds[open], sight.before == nil {
            let top = before.top(of: index) + DiffFileLayout.head - start
            // Its name comes down over lines that keep still, when it is out of sight over them.
            from[open] = top < 0 ? Fold(room: fold.room, anchor: .bottom) : Fold(room: min(fold.room, max(height - top, 0)))
            before     = layout(of: files, from)
        }

        var to = from.mapValues { Fold(room: 0, anchor: $0.anchor) }
        if let target { to[target] = Fold(room: sight.lines[target] ?? 0) }
        var after = layout(of: files, to)
        // Under the pointer it stays. One that was asked for from elsewhere may be out of sight, and goes to the top.
        let end   = after.offset(with: anchor, at: sight.pressed == files[anchor].path ? before.top(of: anchor) - start : 0, in: height)
        sight.pressed = nil
        // What opens has its way as what closes does.
        if let target, let index = place(target) {
            to[target]?.room = min(sight.lines[target] ?? 0, max(height - (after.top(of: index) + DiffFileLayout.head - end), 0))
            after            = layout(of: files, to)
        }

        let passed  = before.files(from: start, to: start + height).hull(after.files(from: end, to: end + height))
        let isFirst = !sight.hasOpened
        sight.hasOpened = true
        sight.moves    += 1
        guard isShown, !reducesMotion, !isFirst, passed.count <= Self.farthest else {
            open = target
            rest(at: end)
            return
        }

        let next = sight.offset - lead - end
        let room = max(lead, -next)
        let held = sight.offset + room - lead
        least = max(room + shift + before.height, room + next + after.height, held + height)
        if room != lead {
            lead = room
            scroll(to: held)
        }
        folds        = from
        sight.before = (before, shift)
        made         = around(passed, of: files.count)

        let move = sight.moves
        let way  = max(abs(next - shift), before.rooms.values.max() ?? 0, after.rooms.values.max() ?? 0)
        withAnimation(SectionTransition.animation) {
            open  = target
            folds = to
            shift = next
        }
        Task {
            try? await Task.sleep(for: SectionTransition.spring.rest(over: way))
            if move == sight.moves { rest(at: sight.offset - lead - shift) }
        }
    }

    /// Everything in its place, and scrolled to `offset`: from where it was held, nothing is seen of it.
    private func rest(at offset: CGFloat) {
        folds = open.map { [$0: Fold(room: sight.lines[$0] ?? 0)] } ?? [:]
        sight.lines  = sight.lines.filter { $0.key == open }
        sight.before = nil
        lead  = 0
        shift = 0
        let height = layout(of: changes.files(of: comparison), folds).height
        // As high as it was for a moment more: a list that gets shorter as it is told to scroll goes to its end instead.
        least = max(height, sight.offset + sight.height)
        let move = sight.moves
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            if move == sight.moves { least = 0 }
        }
        scroll(to: min(max(offset, 0), max(height - sight.height, 0)))
        look()
        settle()
    }

    private func scroll(to offset: CGFloat) {
        guard offset != sight.offset else { return }

        sight.offset = offset
        position.scrollTo(y: offset)
    }

    /// Makes the files that are in sight now.
    private func look() {
        let files  = changes.files(of: comparison)
        let top    = sight.offset - lead
        var seen   = layout(of: files, folds).files(from: top - shift, to: top - shift + sight.height)
        if let before = sight.before {
            seen = seen.hull(before.layout.files(from: top - before.shift, to: top - before.shift + sight.height))
        }
        let next = around(seen, of: files.count)
        if sight.height > 0, next != made { made = next }
    }

    /// In steps, or the list would be drawn again for every file that it scrolls by.
    private func around(_ seen: Range<Int>, of count: Int) -> Range<Int> {
        let first = max(seen.lowerBound - Self.margin, 0) / Self.step * Self.step
        let last  = (seen.upperBound + Self.margin + Self.step - 1) / Self.step * Self.step
        return first ..< max(first, min(last, count))
    }
}

private extension Range where Bound == Int {

    /// From the first of both to the last.
    func hull(_ other: Range) -> Range {
        Swift.min(lowerBound, other.lowerBound) ..< Swift.max(upperBound, other.upperBound)
    }
}
#endif
