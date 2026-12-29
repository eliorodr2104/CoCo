#if os(macOS)
import SwiftUI

/// What SwiftUI draws words with in an inspector, for those of `Details` that are in the window's toolbar: stronger than the
/// window's own where they are to be read first, and paler where they are not.
nonisolated struct InspectorInk: ShapeStyle {

    let isStrong: Bool

    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        guard environment.colorSchemeContrast == .standard else {
            return isStrong ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary)
        }

        return environment.colorScheme == .dark
            ? AnyShapeStyle(.white.opacity(isStrong ? 1 : 0.32))
            : AnyShapeStyle(.black.opacity(isStrong ? 1 : 0.41))
    }
}
#endif
