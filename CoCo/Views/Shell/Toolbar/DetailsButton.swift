#if os(macOS)
import SwiftUI

/// Shows `Details`, or puts them away. Only it follows whether they are there, not the whole window.
struct DetailsButton: View {

    @Binding
    var isPresented: Bool

    var body: some View {
        Button("Details", systemImage: "sidebar.trailing") {
            isPresented.toggle()
        }
        .help(isPresented ? "Hide the details" : "Show what changed in the project")
    }
}
#endif
