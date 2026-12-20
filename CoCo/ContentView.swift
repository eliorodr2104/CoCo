import SwiftUI

struct ContentView: View {

    #if os(macOS)
    let services: AppServices

    init(services: AppServices? = nil) {
        self.services = services ?? AppServices()
    }
    #endif

    var body: some View {
        #if os(macOS)
        ShellView(services: services)
        #else
        ShellView()
        #endif
    }
}

#Preview {
    ContentView()
}
