#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
struct WorkspaceModePickerTests {

    @Test("It takes the room that the chat's title leaves for it")
    func width() {
        let model = ShellBench.makeModel(terminals: TerminalRegistry(engine: StubTerminalEngine()))
        let width = NSHostingView(rootView: WorkspaceModePicker(model: model)).fittingSize.width
        #expect(abs(width - WorkspaceModePicker.width) <= 1, "\(width)")
    }
}
#endif
