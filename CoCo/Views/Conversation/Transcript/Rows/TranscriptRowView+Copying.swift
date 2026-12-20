#if os(macOS)
import AppKit

extension TranscriptRowView {

    /// The copy capsules of the row's finished code blocks. Another row starts
    /// them as "Copy"; the same row growing keeps a "Copied" state still showing.
    func showCopyIcons(_ row: PreparedRow, keepsCopied: Bool) {
        if !keepsCopied { copiedReset?.cancel() }
        let blocks = Set(row.text.blocks.indices.filter {
            row.text.blocks[$0].isCompleteCode && row.geometry.blocks.indices.contains($0)
        })
        for (index, button) in copyIcons where !blocks.contains(index) {
            button.removeFromSuperview()
            copyIcons[index] = nil
        }
        for index in blocks {
            let button = copyIcons[index] ?? makeCopyButton()
            copyIcons[index] = button
            button.tag = index
            if !keepsCopied {
                Self.styleCopyButton(button, copied: false)
            }
        }
        placeCopyIcons()
    }

    private func makeCopyButton() -> NSButton {
        let button = NSButton(frame: .zero)
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = CodeLanguageStyle.copyPillSize.height / 2
        button.layer?.cornerCurve  = .continuous
        button.layer?.masksToBounds = true
        button.imagePosition  = .imageLeading
        button.imageHugsTitle = true
        button.alignment      = .center
        button.target         = self
        button.action         = #selector(codeCopyButtonPressed(_:))
        button.toolTip        = "Copy code"
        button.setAccessibilityElement(false)
        Self.styleCopyButton(button, copied: false)
        addSubview(button)
        return button
    }

    @objc private func codeCopyButtonPressed(_ sender: NSButton) {
        onAction?(.copyBlock(index: sender.tag))
    }

    private static func styleCopyButton(
        _ button: NSButton,
        copied  : Bool
    ) {
        let tint: NSColor = copied ? .systemGreen : .secondaryLabelColor
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
        let symbolName = copied ? "checkmark" : "doc.on.doc"
        button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(symbolConfig)
        button.attributedTitle = NSAttributedString(
            string    : copied ? "Copied" : "Copy",
            attributes: [
                .font           : NSFont.systemFont(ofSize: 10.5, weight: .medium),
                .foregroundColor: tint,
            ]
        )
        button.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.06).cgColor
    }

    func placeCopyIcons() {
        guard let row else { return }
        for (index, button) in copyIcons where row.geometry.blocks.indices.contains(index) {
            button.frame = RowGeometry.copyControl(in: row.geometry.blocks[index], style: style)
                .offsetBy(dx: drift(of: row), dy: 0)
        }
    }

    /// Switches the block's copy capsule to "Copied" with a green checkmark, then resets it.
    func showCopied(block: Int) {
        guard let button = copyIcons[block] else { return }

        Self.styleCopyButton(button, copied: true)
        copiedReset?.cancel()
        copiedReset = Task { [weak button] in
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            guard let button else { return }

            Self.styleCopyButton(button, copied: false)
        }
    }

    /// The image of what `view` shows now, at its size, or nil while it has no size.
    private static func drawnImage(of view: NSView) -> NSImage? {
        let bounds = view.bounds
        guard !bounds.isEmpty, let bitmap = view.bitmapImageRepForCachingDisplay(in: bounds) else { return nil }

        view.cacheDisplay(
            in: bounds,
            to: bitmap
        )
        let image = NSImage(size: bounds.size)
        image.addRepresentation(bitmap)
        return image
    }

    /// Swaps `icon`'s symbol for `image` in Core Animation, as the off-up replace shows it: the old symbol
    /// shrinks and fades where it is while the new one grows in, rising a little; a cross-fade under
    /// Reduce Motion. A symbol effect (`setSymbolImage(_:contentTransition:)`) would leave RenderBox
    /// drawing at every frame any window animates, for the rest of the process.
    static func replace(
        _ icon    : NSImageView,
        with image: NSImage
    ) {
        let old = drawnImage(of: icon)
        icon.image = image
        guard let layer = icon.layer, let parent = layer.superlayer, let old else { return }

        let reduces = MotionPreferences.reducesMotion
        let ghost   = CALayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ghost.frame           = layer.frame
        ghost.contents        = old
        ghost.contentsGravity = .resize
        ghost.opacity         = 0
        parent.addSublayer(ghost)
        CATransaction.commit()

        CATransaction.begin()
        CATransaction.setCompletionBlock { ghost.removeFromSuperlayer() }
        let leaving = CABasicAnimation(keyPath: "opacity")
        leaving.fromValue      = 1
        leaving.toValue        = 0
        leaving.duration       = 0.18
        leaving.timingFunction = CAMediaTimingFunction(name: .easeIn)
        ghost.add(
            leaving,
            forKey: "opacity"
        )
        let entering = CABasicAnimation(keyPath: "opacity")
        entering.fromValue = 0
        entering.toValue   = 1
        entering.duration  = 0.2
        layer.add(
            entering,
            forKey: "replaceOpacity"
        )
        if !reduces {
            let shrinking = CABasicAnimation(keyPath: "transform.scale")
            shrinking.fromValue      = 1
            shrinking.toValue        = 0.5
            shrinking.duration       = 0.18
            shrinking.timingFunction = CAMediaTimingFunction(name: .easeIn)
            ghost.add(
                shrinking,
                forKey: "scale"
            )
            // The view's layer turns about its corner: scale about its middle, from a little lower.
            let middle  = CGPoint(
                x: layer.bounds.midX,
                y: layer.bounds.midY
            )
            var start   = CATransform3DMakeTranslation(-middle.x, -middle.y, 0)
            start       = CATransform3DConcat(start, CATransform3DMakeScale(0.5, 0.5, 1))
            start       = CATransform3DConcat(start, CATransform3DMakeTranslation(middle.x, middle.y + (parent.isGeometryFlipped ? 3 : -3), 0))
            let growing = CASpringAnimation(keyPath: "transform")
            growing.fromValue = NSValue(caTransform3D: start)
            growing.toValue   = NSValue(caTransform3D: CATransform3DIdentity)
            growing.stiffness = 300
            growing.damping   = 20
            growing.duration  = growing.settlingDuration
            layer.add(
                growing,
                forKey: "replaceTransform"
            )
        }
        CATransaction.commit()
    }

    private static func copySymbol(copied: Bool) -> NSImage {
        let name = copied ? "checkmark" : "doc.on.doc"
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
    }

    /// Tints the bubble for a moment and fades the tint out, so the message a
    /// quote led to is found at a glance. Nothing moves, so Reduce Motion keeps it.
    func flash() {
        guard let row else { return }
        let shape = RowGeometry.shape(of: row.item.kind)
        guard shape == .bubble || shape == .document else { return }

        flashAmount = 1
        NSAnimationContext.runAnimationGroup { context in
            context.duration       = 0.6
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().flashAmount = 0
        }
    }

    override static func defaultAnimation(forKey key: NSAnimatablePropertyKey) -> Any? {
        key == "flashAmount" ? CABasicAnimation() : super.defaultAnimation(forKey: key)
    }
}
#endif
