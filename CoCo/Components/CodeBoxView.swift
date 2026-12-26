#if os(macOS)
import AppKit
import SwiftUI

/// Shared Xcode-style code box used for terminal command suggestions and SwiftUI code previews,
/// matching the visual chrome of AppKit-rendered fenced code blocks in the transcript.
struct CodeBoxView: View {

    /// Lets the first click of a double click through, and none of the others: each run is a terminal of its own.
    struct RunGate {

        private var lastClick: ContinuousClock.Instant?

        mutating func admits(
            at instant     : ContinuousClock.Instant = .now,
            within interval: Duration = .seconds(NSEvent.doubleClickInterval)
        ) -> Bool {
            defer { lastClick = instant }
            return lastClick.map { $0.duration(to: instant) > interval } ?? true
        }
    }

    let code          : String
    let language      : String?
    var title         : String?
    var showsRunButton: Bool = false
    var isRunEnabled  : Bool = false
    let onCopy        : () -> Void
    var onRun         : (() -> Void)?

    @State
    private var isCopied = false

    @State
    private var runGate = RunGate()

    @Environment(\.editorTypography)
    private var typography

    @Environment(\.cocoTheme)
    private var theme

    @State
    private var isCopyHovered = false

    private var spec: CodeLanguageStyle.Spec {
        CodeLanguageStyle.spec(for: language)
    }

    private var codeFont: NSFont {
        typography.family.nsFont(size: CGFloat(typography.size))
    }

    private var copyColor: Color {
        isCopied ? .green : isCopyHovered ? .primary : .secondary
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 0
        ) {
            headerBar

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
        .background(Color(theme.surfaceColorName), in: CoCoRadii.shape(CodeLanguageStyle.cornerRadius))
    }

    private var headerBar: some View {
        HStack(spacing: 6) {
            Image(systemName: spec.symbolName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(nsColor: CodeLanguageStyle.iconColor(for: language)))

            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))

                Text(spec.displayName)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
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
                    .font(.system(size: 9.5, weight: isCopied ? .bold : .medium))
                    .id(isCopied)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))

                MetalBlurText(
                    isCopied ? "Copied" : "Copy",
                    font     : .systemFont(ofSize: 10.5, weight: .medium),
                    textColor: copyColor,
                    duration : 0.3
                )
            }
            .animation(.snappy(duration: 0.24), value: isCopied)
            .foregroundStyle(copyColor)
            .padding(.horizontal, 8)
            .frame(height: CodeLanguageStyle.copyPillSize.height)
            .background(
                Color.primary.opacity(isCopyHovered ? 0.1 : 0),
                in: Capsule()
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isCopyHovered = $0 }
        .pointerStyle(.link)
        .accessibilityLabel(isCopied ? "Copied" : "Copy command")
        .help("Copy code")
    }

    private var runButton: some View {
        Button {
            if runGate.admits() { onRun?() }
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
                Color.primary.opacity(isRunEnabled ? 0.08 : 0),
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
