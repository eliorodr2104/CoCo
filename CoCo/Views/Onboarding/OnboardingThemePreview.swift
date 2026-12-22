#if os(macOS)
import SwiftUI

/// Live sample of a conversation in the chosen theme and editor font. It takes whatever height it
/// is given: a taller window shows more code to judge the font by, and there is always some of it
/// under the composer's glass.
struct OnboardingThemePreview: View {

    let viewModel: OnboardingViewModel

    private var theme: CoCoTheme { viewModel.selectedTheme }

    private var accent: Color { Color(theme.accentColorName) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        // In an overlay, so the conversation runs under the composer, as the real one does, instead
        // of stretching the whole stage.
        Color.clear
            .overlay(alignment: .top) {
                conversation
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
            }
            .mask {
                // Gone before the composer's lower edge, so no line is cut in half below it.
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        colors    : [.black, .clear],
                        startPoint: .top,
                        endPoint  : .bottom
                    )
                    .frame(height: 48)
                    Color.clear
                        .frame(height: 16)
                }
            }
            .overlay(alignment: .bottom) {
                composer
                    .padding(16)
            }
            .background(Color(theme.groundColorName), in: shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview: \(theme.title) theme, \(viewModel.editorFontFamily.title) \(viewModel.editorFontSize) points")
    }

    private var conversation: some View {
        VStack(
            alignment: .leading,
            spacing  : 12
        ) {
            bubble("Add a greeting view")

            Text("Here it is:")
                .font(.callout)
                .foregroundStyle(.primary)

            codeBlock(viewSample)

            bubble("Show it in a preview")
            codeBlock(previewSample)
        }
    }

    private func bubble(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Color(theme.bubbleColorName),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    /// The conversation's composer before anything is typed: `ComposerBox` with its own metrics
    /// and the real Send button, on regular glass with only a hint of the theme's surface. The field and the menus are drawn, as here they must not
    /// take focus, clicks or dropped files.
    private var composer: some View {
        let shape = RoundedRectangle(cornerRadius: ComposerBox.cornerRadius, style: .continuous)

        return VStack(
            alignment: .leading,
            spacing  : 0
        ) {
            Text("Message CoCo")
                .font(.system(size: ComposerScrollView.pointSize))
                // What the text view's placeholder comes out as on glass, in light and in dark:
                // unlike a SwiftUI text, it takes no tint from the surface.
                .foregroundStyle(Color(white: 0.5))
                // The text view's own inset, inside the box's padding.
                .padding(.vertical, 4)
                .padding(.horizontal, ComposerBox.fieldInset)
                .padding(.top, 14)
                .padding(.bottom, 6)

            HStack(spacing: 4) {
                Image(systemName: "paperclip")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(.primary)
                    .frame(
                        width : ComposerBox.controlHeight,
                        height: ComposerBox.controlHeight
                    )

                Spacer(minLength: 0)

                // The smallest window leaves less room than the real composer ever has.
                ViewThatFits(in: .horizontal) {
                    modelLabel(showsEffort: true)
                    modelLabel(showsEffort: false)
                }

                ComposerActionButtons(
                    recipient  : "CoCo",
                    isAnswering: false,
                    canSend    : false,
                    canQueue   : false,
                    canSteer   : false,
                    onSend     : {},
                    onStop     : {},
                    onRelease  : nil,
                    onSteer    : nil
                )
            }
            .frame(height: ComposerBox.controlHeight)
            .padding(.horizontal, ComposerBox.rowInset)
            .padding(.bottom, ComposerBox.rowInset)
        }
        .liquidGlassSurface(
            in  : shape,
            tint: ComposerBox.glassTint(theme)
        )
        .allowsHitTesting(false)
    }

    private func modelLabel(showsEffort: Bool) -> some View {
        HStack(spacing: 6) {
            ProviderIcon(
                provider  : .claudeCode,
                size      : 13,
                weight    : .medium,
                showsBadge: false
            )
            .foregroundStyle(.primary)

            Text("Sonnet 4.6")
                .foregroundStyle(.primary)

            if showsEffort {
                Text("Medium")
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .font(.callout)
        .padding(.horizontal, 8)
        .frame(height: ComposerBox.controlHeight)
        .fixedSize()
    }

    // MARK: - Code

    private func codeBlock(_ lines: [Text]) -> some View {
        let size  = CGFloat(viewModel.editorFontSize)
        let shape = CoCoRadii.shape(CoCoRadii.codeBox)

        return HStack(
            alignment: .top,
            spacing  : 0
        ) {
            VStack(
                alignment: .trailing,
                spacing  : viewModel.editorLineSpacing.points
            ) {
                ForEach(lines.indices, id: \.self) { index in
                    Text("\(index + 1)")
                        .monospacedDigit()
                        .foregroundStyle(Color.secondary.opacity(0.6))
                }
            }
            .frame(minWidth: 18, alignment: .trailing)
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .padding(.vertical, 12)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)
                .padding(.vertical, 8)

            VStack(
                alignment: .leading,
                spacing  : viewModel.editorLineSpacing.points
            ) {
                ForEach(lines.indices, id: \.self) { index in
                    lines[index]
                }
            }
            .foregroundStyle(.primary)
            // Long lines run past the edge, as in an editor, rather than ending in an ellipsis.
            .fixedSize()
            .frame(
                minWidth : 0,
                maxWidth : .infinity,
                alignment: .leading
            )
            .clipped()
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .font(Font(viewModel.editorFontFamily.nsFont(size: size) as CTFont))
        .background(Color(theme.surfaceColorName), in: shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
    }

    private var viewSample: [Text] {
        [
            Text("\(keyword("struct")) Greeting: View {"),
            Text("    \(keyword("let")) name: String"),
            Text(verbatim: " "),
            Text("    \(keyword("var")) body: \(keyword("some")) View {"),
            comment("        // Says hello"),
            Text(verbatim: "        Text(\"Hi \\(name)\")"),
            Text(verbatim: "            .font(.title)"),
            Text(verbatim: "    }"),
            Text(verbatim: "}"),
        ]
    }

    private var previewSample: [Text] {
        [
            Text("\(keyword("#Preview")) {"),
            Text(verbatim: "    Greeting(name: \"CoCo\")"),
            Text(verbatim: "}"),
        ]
    }

    private func keyword(_ text: String) -> Text {
        Text(verbatim: text).foregroundStyle(accent)
    }

    private func comment(_ text: String) -> Text {
        Text(verbatim: text).foregroundStyle(.secondary)
    }
}
#endif
