#if os(macOS)
import SwiftUI

/// A `HighlightSketch` in the theme's colours. The blocks of one sketch become those of the next, each a moment after the
/// one before it; with Reduce Motion the pictures fade instead.
struct HighlightSketchView: View {

    let sketch: HighlightSketch

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            if reducesMotion {
                blocks
                    .id(sketch.blocks.map(\.text))
                    .transition(.opacity)
            } else {
                blocks
            }
        }
        .frame(width: HighlightSketch.size.width, height: HighlightSketch.size.height, alignment: .topLeading)
        .animation(reducesMotion ? .linear(duration: 0.15) : nil, value: sketch)
        .accessibilityHidden(true)
    }

    private var blocks: some View {
        ZStack(alignment: .topLeading) {
            ForEach(sketch.blocks.indices, id: \.self) { index in
                let block = sketch.blocks[index]
                view(of: block)
                    .frame(width: block.frame.width, height: block.frame.height)
                    .offset(x: block.frame.minX, y: block.frame.minY)
                    .opacity(block == .spare ? 0 : 1)
                    .animation(
                        reducesMotion ? nil : .spring(duration: 0.52, bounce: 0.16).delay(Double(index) * 0.012),
                        value: block
                    )
            }
        }
    }

    private func view(of block: HighlightSketch.Block) -> some View {
        let shape = CoCoRadii.shape(block.radius)

        return shape
            .fill(fill(block.ink))
            .strokeBorder(Color.primary.opacity(block.ink == .card ? 0.09 : 0))
            .overlay(alignment: block.isCentered ? .center : .leading) {
                if let text = block.text {
                    Text(text)
                        .font(.system(size: 12.5, weight: block.isQuiet ? .regular : .medium))
                        .foregroundStyle(ink(on: block))
                        .lineLimit(1)
                        .fixedSize()
                        .id(text)
                        .transition(.blurReplace)
                }
            }
            .overlay {
                if let symbol = block.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: block.ink == .none ? 13 : 9, weight: block.ink == .none ? .medium : .heavy))
                        .foregroundStyle(ink(on: block))
                        .id(symbol)
                        .transition(.blurReplace)
                }
            }
    }

    private func fill(_ ink: HighlightSketch.Ink) -> Color {
        switch ink {
        case .none:       .clear
        case .card:       Color(theme.surfaceColorName)
        case .raised:     .primary.opacity(0.10)
        case .line:       .primary.opacity(0.16)
        case .accent:     theme.prominent(in: colorScheme).fill
        case .accentWash: Color(theme.accentColorName).opacity(0.18)
        }
    }

    private func ink(on block: HighlightSketch.Block) -> Color {
        if block.ink == .accent { return theme.prominent(in: colorScheme).ink }
        return block.isQuiet ? SettingsInk.quiet : .primary
    }
}
#endif
