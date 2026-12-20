#if os(macOS)
import AppKit
import os

/// ComposerScrollView hosts `ComposerTextView` and sizes itself from one line up to `lineLimit`.
///
/// Height is measured through a dedicated TextKit 1 sizing stack and cached across recent widths
/// so SwiftUI proposals never trigger invalidations inside a layout pass.
final class ComposerScrollView: NSScrollView {

    nonisolated static let maximumLines: Int = 6
    static let pointSize               : CGFloat = 14

    private static let keptWidths: Int = 8
    private static let log = Logger(
        subsystem: "app.coco",
        category : "Composer"
    )

    let textView: ComposerTextView = ComposerTextView(usingTextLayoutManager: false)

    private var measuredHeight : CGFloat = 0
    private var isScrollable   : Bool = false
    private var cachedMetrics  : [CGFloat: (height: CGFloat, isScrollable: Bool)] = [:]
    private let sizingText     : NSTextStorage = NSTextStorage()
    private let sizingLayout   : NSLayoutManager = NSLayoutManager()
    private let sizingContainer: NSTextContainer = NSTextContainer()

    private(set) var measuredLayouts: Int = 0

    var lineLimit: Int = ComposerScrollView.maximumLines {
        didSet {
            cachedMetrics.removeAll()
        }
    }

    init() {
        super.init(
            frame: NSRect(
                x     : 0,
                y     : 0,
                width : 320,
                height: 24
            )
        )
        drawsBackground          = false
        borderType               = .noBorder
        hasVerticalScroller      = false
        hasHorizontalScroller    = false
        autohidesScrollers       = true
        verticalScrollElasticity = .none

        let font                         = NSFont.systemFont(ofSize: Self.pointSize)
        textView.font                    = font
        textView.textColor               = .labelColor
        textView.typingAttributes        = [
            .font           : font,
            .foregroundColor: NSColor.labelColor,
        ]
        textView.isRichText              = false
        textView.importsGraphics         = false
        textView.allowsUndo              = true
        textView.drawsBackground         = false
        textView.textContainerInset      = NSSize(
            width : 0,
            height: 4
        )
        textView.minSize                 = .zero
        textView.maxSize                 = NSSize(
            width : CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.isVerticallyResizable   = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask        = [.width]
        textView.textContainer?.widthTracksTextView = true
        // The box's horizontal padding aligns the text; the container adds none.
        textView.textContainer?.lineFragmentPadding = 0
        textView.setAccessibilityHelp(
            "Return sends. Shift-Return or Option-Return starts a new line. "
                + "Tab indents and Shift-Tab outdents. Control-Tab moves to the next control."
        )
        textView.frame = NSRect(
            origin: .zero,
            size  : contentSize
        )

        documentView = textView
        sizingLayout.addTextContainer(sizingContainer)
        sizingText.addLayoutManager(sizingLayout)

        setContentHuggingPriority(
            .required,
            for: .vertical
        )
        setContentCompressionResistancePriority(
            .required,
            for: .vertical
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var intrinsicContentSize: NSSize {
        NSSize(
            width : NSView.noIntrinsicMetric,
            height: fittingHeight
        )
    }

    var fittingHeight: CGFloat {
        fittingHeight(forWidth: bounds.width)
    }

    /// Returns the required height at `width`, clamped between one line and `lineLimit`.
    func fittingHeight(forWidth width: CGFloat) -> CGFloat {
        let metrics = metrics(forWidth: width)
        updateScrollability(metrics.isScrollable)
        return metrics.height
    }

    override func scrollWheel(with event: NSEvent) {
        if isScrollable {
            super.scrollWheel(with: event)
        } else {
            nextResponder?.scrollWheel(with: event)
        }
    }

    override func layout() {
        super.layout()
        if !isScrollable, contentView.bounds.origin.y != 0 {
            contentView.scroll(to: .zero)
            reflectScrolledClipView(contentView)
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = newSize.width != bounds.width
        super.setFrameSize(newSize)
        guard widthChanged, newSize.width > 0 else { return }

        updateScrollability(metrics(forWidth: newSize.width).isScrollable)
    }

    /// Invalidates the intrinsic height when text changes require a resize outside a layout pass.
    func updateHeight() {
        cachedMetrics.removeAll()
        let nextHeight = fittingHeight
        guard nextHeight != measuredHeight else { return }

        Self.log.notice(
            "Composer height \(self.measuredHeight, privacy: .public) -> \(nextHeight, privacy: .public) at width \(self.bounds.width, privacy: .public)"
        )
        measuredHeight = nextHeight
        invalidateIntrinsicContentSize()
    }

    private func metrics(forWidth width: CGFloat) -> (height: CGFloat, isScrollable: Bool) {
        if let cached = cachedMetrics[width] {
            return cached
        }

        let lineHeight    = defaultLineHeight
        let verticalInset = textView.textContainerInset.height * 2
        let maximumHeight = lineHeight * CGFloat(lineLimit)
        // Measure one line past the cap so overflowing text always clamps cleanly to maximumHeight.
        let textHeight    = measuredTextHeight(
            forWidth: width,
            upTo    : maximumHeight + lineHeight
        )
        let result = (
            height      : (min(max(textHeight, lineHeight), maximumHeight) + verticalInset).rounded(.up),
            isScrollable: textHeight > maximumHeight + 0.5
        )

        if cachedMetrics.count >= Self.keptWidths {
            cachedMetrics.removeAll()
        }
        cachedMetrics[width] = result
        return result
    }

    private func updateScrollability(_ shouldScroll: Bool) {
        guard shouldScroll != isScrollable else { return }

        isScrollable             = shouldScroll
        hasVerticalScroller      = shouldScroll
        verticalScrollElasticity = shouldScroll ? .automatic : .none
        if !shouldScroll, contentView.bounds.origin.y != 0 {
            contentView.scroll(to: .zero)
            reflectScrolledClipView(contentView)
        }
    }

    private var defaultLineHeight: CGFloat {
        guard let layoutManager = textView.layoutManager,
              let font = textView.font else {
            return Self.pointSize
        }
        return layoutManager.defaultLineHeight(for: font)
    }

    private func measuredTextHeight(
        forWidth width: CGFloat,
        upTo limit    : CGFloat
    ) -> CGFloat {
        guard let storage = textView.textStorage else { return 0 }

        sizingText.setAttributedString(storage)
        sizingContainer.size = NSSize(
            width : width,
            height: CGFloat.greatestFiniteMagnitude
        )
        sizingContainer.lineFragmentPadding = textView.textContainer?.lineFragmentPadding ?? 0
        sizingLayout.ensureLayout(
            forBoundingRect: NSRect(
                x     : 0,
                y     : 0,
                width : width,
                height: limit
            ),
            in: sizingContainer
        )
        measuredLayouts += 1
        return sizingLayout.usedRect(for: sizingContainer).height
    }
}
#endif
