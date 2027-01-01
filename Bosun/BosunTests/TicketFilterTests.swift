import Foundation
import Testing
@testable import Bosun

@MainActor
struct TicketFilterTests {
    private let faq = PreviewData.ticket("APP-44", "Kasse – FAQ-Frage zu mehreren Lieferadressen", severity: .low, target: "shop.acme.com")
    private let fee = PreviewData.ticket("LIB-12", "Gebühr im Rechner falsch", severity: .high, mode: "plan-first", target: "acme.com")
    private let bare = PreviewData.ticket("ML-01", "Formular-Testeinsendungen", severity: nil, mode: nil, target: nil)

    @Test func emptyFilterLetsEverythingThrough() {
        #expect(!TicketFilter.empty.isActive)
        #expect([faq, fee, bare].allSatisfy(TicketFilter.empty.matches))
        #expect(!TicketFilter(text: "   ").isActive)
    }

    @Test func textIgnoresCaseAndAccentsAndSearchesID() {
        #expect(TicketFilter(text: "faq").matches(faq))
        #expect(TicketFilter(text: "gebuhr").matches(fee))
        #expect(TicketFilter(text: "lib-12").matches(fee))
        #expect(TicketFilter(text: "kasse adressen").matches(faq))
        #expect(!TicketFilter(text: "kasse gebühr").matches(faq))
    }

    @Test func textAlsoFindsSeverityAndTarget() {
        #expect(TicketFilter(text: "high").matches(fee))
        #expect(!TicketFilter(text: "high").matches(faq))
        #expect(TicketFilter(text: "Low").matches(faq))
        #expect(TicketFilter(text: "acme.com").matches(fee))
        #expect(TicketFilter(text: "faq low").matches(faq))
    }

    @Test func facetsNarrowDown() {
        #expect(TicketFilter(prefixes: ["LIB"]).matches(fee))
        #expect(!TicketFilter(prefixes: ["LIB"]).matches(faq))
        #expect(TicketFilter(targets: ["shop.acme.com"]).matches(faq))
        #expect(!TicketFilter(targets: ["shop.acme.com"]).matches(bare))
        #expect(TicketFilter(severities: [.high, .low]).matches(faq))
        #expect(!TicketFilter(severities: [.high]).matches(bare))
        #expect(TicketFilter(onlyPlanFirst: true).matches(fee))
        #expect(!TicketFilter(onlyPlanFirst: true).matches(faq))
    }

    @Test func combinationMustMatchAll() {
        let filter = TicketFilter(text: "gebühr", prefixes: ["LIB"], severities: [.high])
        #expect(filter.matches(fee))
        #expect(!TicketFilter(text: "gebühr", severities: [.low]).matches(fee))
        #expect(filter.activeCount == 2)
    }

    @Test func prefixOfID() {
        #expect(TicketFilter.prefix(of: "APP-44") == "APP")
        #expect(TicketFilter.prefix(of: "PB-108") == "PB")
        #expect(TicketFilter.prefix(of: "SHORT") == "SHORT")
    }
}
