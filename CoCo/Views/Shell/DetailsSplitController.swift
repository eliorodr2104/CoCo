#if os(macOS)
import AppKit
import SwiftUI

/// Holds the middle of the window and `Details`, which keep their width while the window gets another one and are as wide
/// again when they come back.
final class DetailsSplitController: NSSplitViewController {

    /// Wide enough for a terminal's 80 columns.
    static let maximumWidth: CGFloat = 680
    static let minimumMain : CGFloat = 320

    let main    = NSHostingController(rootView: AnyView(EmptyView()))
    let details = NSHostingController(rootView: AnyView(EmptyView()))

    /// Told when `Details` were put away or brought back by something else than `show`.
    var onCollapse: (Bool) -> Void = { _ in }

    /// Told how wide they are once their edge is let go.
    var onRest: (CGFloat) -> Void = { _ in }

    /// An inspector's: its words have the colours they have on its glass.
    private(set) lazy var column = NSSplitViewItem(inspectorWithViewController: details)
    private var isShown   = false
    /// How many times they are opening or closing by now, one over the other.
    private var moves     = 0
    private var collapsing: NSKeyValueObservation?
    /// Who has the keyboard in them, as long as they are open again before they were closed.
    private weak var keyboard: NSResponder?
    private var focusing  : NSKeyValueObservation?
    /// The edge the toolbar was laid out for, and in how many more turns it is to be laid out for it.
    private var toolbarEdge: CGFloat = 0
    private var toolbarRounds = 0
    /// Whether what is laid out by now is kept from the screen until the toolbar is as well.
    private(set) var isPictureHeld = false
    /// The toolbar's view with the tabs and buttons of `Details`, told of when AppKit puts it somewhere.
    private weak var toolbarRow: NSView?

    override func loadView() {
        // Not any later: the split view can not be another one once there is a view.
        let view = DetailsSplitView()
        view.isVertical   = true
        // The other one has a knob in its middle.
        view.dividerStyle = .thin
        view.onRest       = { [weak self] in self?.tellWidth() }
        splitView = view
        super.loadView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // They take the room they are given, and are not asked at each step how little would do.
        main.sizingOptions    = []
        details.sizingOptions = []

        let middle = NSSplitViewItem(viewController: main)
        middle.minimumThickness = Self.minimumMain
        // The window's changes of width are its own.
        middle.holdingPriority  = .defaultLow - 1
        details.view.frame.size.width = ChatInspector.width
        column.canCollapse      = true
        column.isCollapsed      = true
        column.minimumThickness = ChatInspector.minimumWidth
        column.maximumThickness = Self.maximumWidth

        addSplitViewItem(middle)
        addSplitViewItem(column)

        collapsing = column.observe(\.isCollapsed) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.followCollapse() }
        }
    }

    override func splitViewDidResizeSubviews(_ notification: Notification) {
        super.splitViewDidResizeSubviews(notification)
        // Not their width: they slide in as wide as they are to be. Nor the middle's view, which is inside this one and gets
        // there only later in the same layout: the divider is a step ahead of it.
        guard let middle = splitView.arrangedSubviews.first else { return }

        let edge = middle.frame.width
        guard edge != toolbarEdge else { return }

        toolbarEdge = edge
        if (splitView as? DetailsSplitView)?.isPulled == true { holdPicture() }
        placeBesideDivider()
        layOutToolbar()
    }

    /// Has the toolbar place its items over the column in the step that moves its edge, and not only in the step after: AppKit
    /// finds out what SwiftUI made of them too late for its own layout. So they are placed anew right before Core Animation
    /// takes what there is, and in the few turns after that as well: there the title gets its width, and would else be left in
    /// the middle of the room it had.
    private func layOutToolbar() {
        let isFollowed = toolbarRounds > 0
        toolbarRounds  = 4
        guard !isFollowed else { return }

        let commit   = 2_000_000
        // It keeps this for those few turns: a picture that is held has to be let go.
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, commit - 1) { observer, _ in
            MainActor.assumeIsolated {
                self.toolbarRounds -= 1
                if self.toolbarRounds == 0 { CFRunLoopObserverInvalidate(observer) } else { CFRunLoopWakeUp(CFRunLoopGetMain()) }
                self.placeToolbarItems()
                self.releasePicture()
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    /// While the divider is held AppKit shows each step by itself, before the toolbar is where it belongs, and then all of it
    /// was drawn once more with that. Core Animation shows nothing as long as a transaction is open.
    private func holdPicture() {
        if isPictureHeld {
            // The pointer is faster than the run loop comes to rest: the step before is not to be left out for it.
            placeToolbarItems()
            releasePicture()
            CATransaction.flush()
        }
        isPictureHeld = true
        CATransaction.begin()
    }

    private func releasePicture() {
        guard isPictureHeld else { return }

        isPictureHeld = false
        CATransaction.commit()
    }

    /// Puts what the toolbar has before `Details` beside their divider, and their row at the window's edge, by hand. A step
    /// of their way is taken as the picture is already on its way to the screen, where nothing holds it back, and SwiftUI
    /// gives their row its width only after that: laid out by AppKit alone, the toolbar is a step behind the divider, and
    /// has the row in the middle of the place it had. AppKit comes to the same places once it knows the width.
    ///
    /// Also heard from the row: AppKit can lay the toolbar out once more, with the old width, after the divider has moved.
    @objc
    private func placeBesideDivider() {
        guard let window = view.window, let middle = splitView.arrangedSubviews.first,
              // With something in the overflow menu there is no telling what is where.
              let items = window.toolbar?.items, window.toolbar?.visibleItems?.count == items.count,
              // Not the title, which begins where the middle does.
              let space = items.firstIndex(where: { $0.itemIdentifier == .flexibleSpace }),
              let row = items.last?.view, let item = row.superview, let bar = item.superview,
              let button = items.dropLast().last?.view
        else { return }

        if toolbarRow !== row {
            toolbarRow = row
            NotificationCenter.default.addObserver(self, selector: #selector(placeBesideDivider), name: NSView.frameDidChangeNotification, object: row)
        }
        let inset  = InspectorToolbarPose.inset
        let column = window.frame.width - middle.convert(middle.bounds, to: nil).maxX
        let width  = InspectorToolbarPose(column: column).width + 2 * inset
        let shift  = item.convert(item.bounds, to: nil).maxX - width - inset - button.convert(button.bounds, to: nil).maxX
        if shift != 0 {
            for other in items[space...].dropLast() {
                // All of the item, with the glass the toolbar draws behind it.
                var moved = other.view
                while let view = moved, view.superview !== bar { moved = view.superview }
                moved?.frame.origin.x += shift
            }
        }
        let x = item.bounds.width - row.frame.width
        if row.frame.origin.x != x { row.frame.origin.x = x }
    }

    private func placeToolbarItems() {
        guard let window = view.window else { return }

        var top : NSView?
        var next = window.toolbar?.visibleItems?.last?.view?.superview
        while let bar = next, bar !== window.contentView?.superview {
            bar.needsLayout = true
            top  = bar
            next = bar.superview
        }
        top?.layoutSubtreeIfNeeded()
    }

    func show(_ shows: Bool, isAnimated: Bool) {
        guard shows != isShown else { return }

        isShown = shows
        guard isAnimated, view.window != nil else {
            column.isCollapsed = !shows
            return
        }

        moves += 1
        if shows, moves > 1 { followKeyboard() }
        NSAnimationContext.runAnimationGroup { _ in
            column.animator().isCollapsed = !shows
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.settle() }
        }
    }

    /// Asked to open them on the way, AppKit can still come to the end of closing them: it hides them, and takes the keyboard
    /// from what is in them.
    private func settle() {
        moves -= 1
        if isShown, column.isCollapsed {
            column.isCollapsed = false
            if let window = view.window, let keyboard, window.firstResponder === window { window.makeFirstResponder(keyboard) }
        }
        guard moves == 0 else { return }

        if !isShown, !column.isCollapsed { column.isCollapsed = true }
        focusing = nil
        keyboard = nil
    }

    private func followKeyboard() {
        focusing = view.window?.observe(\.firstResponder) { [weak self] window, _ in
            MainActor.assumeIsolated {
                guard let self, let view = window.firstResponder as? NSView, view.isDescendant(of: self.details.view) else { return }

                self.keyboard = view
            }
        }
    }

    private func tellWidth() {
        guard !column.isCollapsed else { return }

        onRest(details.view.frame.width)
    }

    private func followCollapse() {
        guard moves == 0, column.isCollapsed == isShown else { return }

        isShown = !column.isCollapsed
        onCollapse(column.isCollapsed)
    }
}
#endif
