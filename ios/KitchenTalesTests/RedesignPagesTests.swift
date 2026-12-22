import Testing
@testable import KitchenTales

/// The words on the pages brought to the "Revista" style after the four main screens.
@MainActor
struct RedesignPagesTests {
    @Test func planButtonSaysHowManyDinners() {
        #expect(PlanWeekView.proposeLabel(0) == "Alege cel puțin o seară")
        #expect(PlanWeekView.proposeLabel(1) == "Propune o cină")
        #expect(PlanWeekView.proposeLabel(5) == "Propune 5 cine")
    }

    @Test func everyStoryLengthExplainsItself() {
        for item in CreateStoryFlow.lengths {
            #expect(CreateStoryFlow.lengthNote(item.id) == item.note)
        }
        #expect(CreateStoryFlow.lengthNote("alta") == "")
    }

    @Test func medalsLineCountsAgainstAll() {
        #expect(InsigneView.countLine(3) == "3 din \(BadgeCatalog.all.count) adunate")
    }
}
