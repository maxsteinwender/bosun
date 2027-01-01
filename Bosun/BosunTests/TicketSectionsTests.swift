import Testing
@testable import Bosun

struct TicketSectionsTests {
    @Test func planAndResultGoToPlanTab() {
        let body = "## Problem\nText\n\n## Akzeptanzkriterien\n- [ ] A\n\n## Plan\n1. Schritt\n\n## Result\nGebaut.\n"
        let split = TicketSections.split(body)
        #expect(split.description == "## Problem\nText\n\n## Akzeptanzkriterien\n- [ ] A")
        #expect(split.plan == "## Plan\n1. Schritt\n\n## Result\nGebaut.")
    }

    @Test func placeholdersMeanNoPlan() {
        let split = TicketSections.split("## Problem\nX\n\n## Plan\n_(leer)_\n\n## Result\n_(leer, Claude füllt am Ende)_\n")
        #expect(split.plan == nil)
        #expect(split.description == "## Problem\nX")
    }

    @Test func textWithoutHeadingsIsDescription() {
        let split = TicketSections.split("Nur ein Satz.")
        #expect(split.description == "Nur ein Satz.")
        #expect(split.plan == nil)
    }
}
