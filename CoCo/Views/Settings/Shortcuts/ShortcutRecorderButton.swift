#if os(macOS)
import AppKit
import SwiftUI

/// Shows a shortcut and, after a click, records the next key combination. Escape cancels.
struct ShortcutRecorderButton: View {

    private static let escapeKeyCode: UInt16 = 53

    let actionTitle: String
    let binding    : ShortcutBinding
    let onRecord   : (ShortcutBinding) -> Void

    @State
    private var isRecording = false

    @State
    private var monitor: Any?

    var body: some View {
        Button {
            if isRecording {
                stop()
            } else {
                start()
            }
        } label: {
            Text(isRecording ? "Type shortcut…" : binding.displayText)
                .font(.callout.weight(.medium).monospacedDigit())
                .foregroundStyle(isRecording ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(minWidth: 96)
        }
        .help("Click, then press the new shortcut. Escape cancels.")
        .accessibilityLabel("\(actionTitle) shortcut")
        .accessibilityValue(isRecording ? "Recording" : binding.displayText)
        .onDisappear(perform: stop)
    }

    private func start() {
        isRecording = true
        // A local monitor sees ⌘ combinations before menus do, and only while this app is active.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            guard event.type == .keyDown else {
                stop()
                return event
            }
            if event.keyCode == Self.escapeKeyCode {
                stop()
            } else if let recorded = ShortcutBinding(event: event) {
                stop()
                onRecord(recorded)
            }
            return nil
        }
    }

    private func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        isRecording = false
    }
}

#Preview("Shortcut Recorder · Dark") {
    ShortcutRecorderButton(
        actionTitle: "New Chat",
        binding    : ShortcutAction.newChat.defaultBinding,
        onRecord   : { _ in }
    )
    .padding()
    .preferredColorScheme(.dark)
}
#endif
