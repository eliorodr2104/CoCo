#if os(macOS)
import AppKit
import SwiftUI

/// Shared Xcode-style code box used for terminal command suggestions and SwiftUI code previews,
/// matching the visual chrome of AppKit-rendered fenced code blocks in the transcript.
struct CodeBoxView: View {

    let code          : String
    let language      : String?
    var title         : String?
    var showsRunButton: Bool = false
    var isRunEnabled  : Bool = false
    let onCopy        : () -> Void
    var onRun         : (() -> Void)?

    @State
    private var isCopied = false

    @Environment(\.editorTypography)
    private var typography

    @Environment(\.cocoTheme)
    private var theme

    private var spec: CodeLanguageStyle.Spec {
        CodeLanguageStyle.spec(for: language)
    }

    private var codeFont: NSFont {
        typography.family.nsFont(size: CGFloat(typography.size))
    }

    private var borderColor: Color {
        isCopied ? Color.green.opacity(0.35) : Color.primary.opacity(0.10)
    }

    private var copyColor: Color {
        isCopied ? Color.green : Color.secondary
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 0
        ) {
            headerBar

            Rectangle()
                .fill(Color.primary.opacity(0.06))
                .frame(height: 1)

            HStack(
                alignment: .top,
                spacing  : 0
            ) {
                if spec.isShell {
                    Text("$")
                        .font(Font(codeFont as CTFont))
                        .foregroundStyle(.tertiary)
                        .padding(.vertical, CodeLanguageStyle.codeVerticalPadding)
                        .padding(.leading, CodeLanguageStyle.codeHorizontalPadding)
                        .padding(.trailing, -3)
                        .accessibilityHidden(true)
                }

                Text(CodeLanguageStyle.highlighted(code, language: language, font: codeFont))
                    .font(Font(codeFont as CTFont))
                    .lineSpacing(typography.lineSpacing)
                    .textSelection(.enabled)
                    .fixedSize(
                        horizontal: false,
                        vertical  : true
                    )
                    .padding(.horizontal, CodeLanguageStyle.codeHorizontalPadding)
                    .padding(.vertical, CodeLanguageStyle.codeVerticalPadding)
                    .frame(
                        maxWidth : .infinity,
                        alignment: .leading
                    )
            }
            .fixedSize(
                horizontal: false,
                vertical  : true
            )
        }
        .background(
            Color(theme.surfaceColorName),
            in: CoCoRadii.shape(CodeLanguageStyle.cornerRadius)
        )
        .overlay {
            CoCoRadii.shape(CodeLanguageStyle.cornerRadius)
                .strokeBorder(
                    borderColor,
                    lineWidth: 1
                )
        }
    }

    private var headerBar: some View {
        HStack(spacing: 6) {
            Image(systemName: spec.symbolName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(nsColor: CodeLanguageStyle.iconColor(for: language)))

            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                Text(spec.displayName)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
            } else {
                Text(spec.displayName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            copyButton

            if showsRunButton {
                runButton
            }
        }
        .padding(.horizontal, 11)
        .frame(height: CodeLanguageStyle.headerHeight)
    }

    private var copyButton: some View {
        Button {
            onCopy()
            isCopied = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                isCopied = false
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10, weight: .medium))
                Text(isCopied ? "Copied" : "Copy")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(copyColor)
            .padding(.horizontal, 8)
            .frame(height: CodeLanguageStyle.copyPillSize.height)
            .background(
                Color.primary.opacity(0.06),
                in: Capsule()
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Copy code")
    }

    private var runButton: some View {
        Button {
            onRun?()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "play.fill")
                    .font(.system(size: 9, weight: .semibold))
                Text("Run")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(isRunEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
            .padding(.horizontal, 8)
            .frame(height: CodeLanguageStyle.copyPillSize.height)
            .background(
                Color.primary.opacity(isRunEnabled ? 0.08 : 0.04),
                in: Capsule()
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isRunEnabled)
        .help(isRunEnabled ? "Run command in app terminal." : "Run in app terminal (coming soon).")
        .accessibilityLabel(isRunEnabled ? "Run command" : "Run command (unavailable until embedded terminal is connected)")
    }
}
#endif
