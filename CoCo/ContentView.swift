import SwiftUI

struct ContentView: View {

    #if os(macOS)
    let model: ShellModel
    #endif

    var body: some View {
        #if os(macOS)
        ShellView(model: model)
        #else
        ShellView()
        #endif
    }
}

#Preview {
    #if os(macOS)
    ContentView(model: ShellModel(services: .makePreviewServices()))
    #else
    ContentView()
    #endif
}
