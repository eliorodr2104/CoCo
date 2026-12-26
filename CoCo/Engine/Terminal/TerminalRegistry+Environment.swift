#if os(macOS)
import SwiftUI

extension EnvironmentValues {

    /// Where a view can start a terminal of its own; nil where there is none, as in previews.
    @Entry var terminalRegistry: TerminalRegistry?
}
#endif
