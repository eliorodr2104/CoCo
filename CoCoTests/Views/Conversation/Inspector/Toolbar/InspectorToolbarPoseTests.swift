#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("The toolbar over Details as they open")
struct InspectorToolbarPoseTests {

    @Test("Closed there is one round button, and open there are two on one glass with the tabs before them")
    func ends() {
        let closed = InspectorToolbarPose(column: 0)
        #expect((closed.reveal, closed.width, closed.pill, closed.strip) == (0, 36, 36, 0))

        let open = InspectorToolbarPose(column: ChatInspector.width)
        #expect((open.reveal, open.width, open.pill) == (1, ChatInspector.width - 8, 74))
        #expect(open.strip == ChatInspector.width - 8 - 74 - 4)
        #expect(InspectorToolbarPose(column: ChatInspector.minimumWidth).reveal == 1)
    }

    @Test("At each step it is as wide as the column has come, and nothing ever goes back")
    func way() {
        var before = InspectorToolbarPose(column: 0)
        for column in stride(from: CGFloat(0), through: 700, by: 1) {
            let pose = InspectorToolbarPose(column: column)
            #expect(pose.width == max(column - 8, 36))
            #expect(pose.reveal >= before.reveal && pose.pill >= before.pill && pose.strip >= before.strip)
            #expect(pose.pill <= pose.width && (0 ... 1).contains(pose.reveal))
            // Not more than a step of its own for a step of the column's.
            #expect(pose.pill - before.pill <= 1)
            before = pose
        }
    }
}
#endif
