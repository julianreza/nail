import Foundation
import Testing
@testable import NailCore

@Suite struct WorkflowChangesTests {
    @Test func untouchedLibraryStoresNothing() {
        let changes = WorkflowChanges(library: Workflow.builtIns, base: Workflow.builtIns)
        #expect(changes.changed.isEmpty && changes.deleted.isEmpty)
    }

    @Test func otherBuiltInsStillGetUpdates() {
        var library = Workflow.builtIns
        library[0].name = "Fitur saya"
        let changes = WorkflowChanges(library: library, base: Workflow.builtIns)
        var newer = Workflow.builtIns
        newer[1].purpose = "Versi baru"
        let result = changes.library(base: newer)
        #expect(result[0].name == "Fitur saya" && result[1].purpose == "Versi baru")
    }

    @Test func deletedAndCustomWorkflowsStayThatWay() {
        let custom = Workflow(id: "alur-saya", name: "Alur saya", purpose: "", stages: Workflow.builtIns[2].stages)
        let library = [custom] + Workflow.builtIns.dropFirst()
        #expect(WorkflowChanges(library: library, base: Workflow.builtIns).library(base: Workflow.builtIns) == library)
    }

    @Test func emptyLibraryStaysEmpty() {
        #expect(WorkflowChanges(library: [], base: Workflow.builtIns).library(base: Workflow.builtIns).isEmpty)
    }

    @Test func newBuiltInAppearsAtTheEnd() {
        let changes = WorkflowChanges(library: Workflow.builtIns, base: Workflow.builtIns)
        let added = Workflow(id: "baru", name: "Baru", purpose: "", stages: Workflow.builtIns[2].stages)
        #expect(changes.library(base: Workflow.builtIns + [added]).last?.id == "baru")
    }
}
