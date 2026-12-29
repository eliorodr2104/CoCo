import Foundation
import Testing
@testable import CoCo

struct PlanStepTests {

    @Test("A step's detail is read under any of its names, and is nothing when it adds nothing", arguments: ["detail", "details", "description", "explanation"])
    func readsDetail(key: String) throws {
        let step = try #require(PlanStep(json: .object(["step": .string("Fix"), "status": .string("inProgress"), key: .string(" Read  it \n\n then\tmend it ")])))
        #expect(step == PlanStep("Fix", .inProgress, detail: "Read it\nthen mend it"))
        #expect(PlanStep("Fix", detail: "Fix").detail == nil && PlanStep("Fix", detail: " \n").detail == nil)
    }

    @Test("Details go through the chat's file, whatever they look like, and a plan from before is read as it was")
    func keepsDetail() {
        let steps = [
            PlanStep("Look", .completed, detail: "[x] not a step\n[ ] nor this"), PlanStep("Fix", .inProgress),
            PlanStep("Test", detail: String(repeating: "long ", count: 900)),
        ]
        #expect(PlanStep.read(PlanStep.written(steps)) == steps)
        #expect(PlanStep.read("[x] Look\n[~] Fix\n[ ] Test") == [PlanStep("Look", .completed), PlanStep("Fix", .inProgress), PlanStep("Test")])
        #expect(PlanStep.written([PlanStep("Look", .completed), PlanStep("Fix")]) == "[x] Look\n[ ] Fix")
        #expect(PlanStep.read("    no step yet\n[ ] Look") == [PlanStep("Look")])
    }
}
