#if os(macOS)
import SwiftUI

extension ComposerBox {

    /// Part identifies each layout region reported through `composerBoxParts`.
    enum Part: Hashable, CaseIterable {

        case strip
        case box
        case attachments
        case field
        case attach
        case mode
        case connectors
        case model
        case actions
    }

    /// PartsReport receives window-space frames (top-left origin) as the box lays out its parts.
    struct PartsReport: Equatable {

        let report: (Part, CGRect) -> Void

        func callAsFunction(
            _ part : Part,
            _ frame: CGRect
        ) {
            report(
                part,
                frame
            )
        }

        // Reporting observes layout without changing what the box draws.
        static func == (
            lhs: Self,
            rhs: Self
        ) -> Bool {
            true
        }
    }
}

extension EnvironmentValues {

    /// Receives layout frames for each part of a `ComposerBox` when set; nil disables measurement.
    @Entry
    var composerBoxParts: ComposerBox.PartsReport?
}

extension View {

    @ViewBuilder
    func part(
        _ part  : ComposerBox.Part,
        _ report: ComposerBox.PartsReport?
    ) -> some View {
        if let report {
            onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                report(
                    part,
                    frame
                )
            }
        } else {
            self
        }
    }
}
#endif
