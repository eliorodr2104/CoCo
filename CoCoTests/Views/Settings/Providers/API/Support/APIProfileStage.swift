#if os(macOS)
import AppKit
import SwiftUI
@testable import CoCo

/// The API profiles in a window of their own, with servers that are kept nowhere and asked nothing.
@MainActor
final class APIProfileStage {

    @Observable
    final class Choice {

        var kind: APIProfileKind = .ollama
    }

    private struct Host: View {

        @Bindable
        var choice: Choice

        let stores: [CLIProxyStore]

        var body: some View {
            ScrollView {
                if let store = stores.first(where: { $0.kind == choice.kind }) {
                    APIProfileSection(stores: stores, store: store, kind: $choice.kind)
                        .padding(28)
                }
            }
            .toggleStyle(.settings)
            .buttonStyle(.settings)
        }
    }

    let choice = Choice()
    let stores: [CLIProxyStore]
    let window: NSWindow

    init(size: CGSize = CGSize(width: 696, height: 1200)) async {
        let first = CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil))
        stores = [first] + [.ollama, .openRouter, .custom].map(first.sibling)
        for store in stores { await store.load() }
        window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Host(choice: choice, stores: stores))
        window.layoutIfNeeded()
    }

    func store(_ kind: APIProfileKind) -> CLIProxyStore? {
        stores.first { $0.kind == kind }
    }

    /// Where the address is typed: the only field that is not for a key.
    var addressField: NSTextField? {
        fields.first { !($0 is NSSecureTextField) }
    }

    var keyFields: [NSTextField] {
        fields.filter { $0 is NSSecureTextField }
    }

    private var fields: [NSTextField] {
        window.contentView.map(Self.fields) ?? []
    }

    private static func fields(in view: NSView) -> [NSTextField] {
        view.subviews.flatMap { child in
            ((child as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? []) + fields(in: child)
        }
    }

    /// Lets the window draw until `isDone`, or for as long as any change takes.
    func wait(until isDone: () -> Bool) async {
        for _ in 0 ..< 200 where !isDone() {
            window.layoutIfNeeded()
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}
#endif
