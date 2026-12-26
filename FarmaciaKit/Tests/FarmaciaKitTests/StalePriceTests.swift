import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Same price for months while the cost went up")
struct StalePriceTests {
    private static let mexico = TimeZone(identifier: "America/Mexico_City")!
    private static func day(_ text: String) -> Date { LocalDay.date(from: text, timeZone: mexico)! }
    private static let costs = [(cost: 6.0, date: day("2025-11-10")), (cost: 7.5, date: day("2026-08-01")), (cost: 5.0, date: day("2025-03-01"))]

    private func text(since: String? = "2026-01-15", cost: Double? = 7.5, costs: [(cost: Double, date: Date)] = Self.costs,
                      hasCostWarning: Bool = false, now: String = "2026-12-25") -> String? {
        StalePrice.text(since: since.map(Self.day), cost: cost, costs: costs, hasCostWarning: hasCostWarning,
                        now: Self.day(now), timeZone: Self.mexico)
    }

    @Test("given a price from January and a cost of $6 then and $7.50 now, says since when and how much")
    func stale() {
        #expect(text() == "Mismo precio desde ene 2026 · el costo subió 25% desde entonces")
    }

    @Test("given the low-margin warning, only that one shows")
    func neverBoth() { #expect(text(hasCostWarning: true) == nil) }

    @Test("starts at six months to the day", arguments: [("2026-07-14", false), ("2026-07-15", true)])
    func sixMonths(now: String, shows: Bool) { #expect((text(now: now) != nil) == shows) }

    @Test("given a cost that's the same, lower, or up by less than 1%, says nothing", arguments: [6.0, 5.0, 6.02])
    func noRise(cost: Double) { #expect(text(cost: cost) == nil) }

    @Test("given no date from the server, no cost, or no cost from back then, says nothing")
    func unknown() {
        #expect(text(since: nil) == nil)
        #expect(text(cost: nil) == nil)
        #expect(text(costs: [(cost: 6, date: Self.day("2026-02-01"))]) == nil)
        #expect(text(costs: [(cost: 0, date: Self.day("2025-02-01"))]) == nil)
    }

    @Test("given a new product, whose first cost is saved just after its price, that's the cost it started with")
    func newProduct() {
        let created = Self.day("2026-01-15").addingTimeInterval(12 * 3600)
        func text(_ costs: [(cost: Double, date: Date)]) -> String? {
            StalePrice.text(since: created, cost: 7.5, costs: costs, hasCostWarning: false, now: Self.day("2026-12-25"), timeZone: Self.mexico)
        }
        let first = (cost: 6.0, date: created.addingTimeInterval(1)), rise = (cost: 7.5, date: Self.day("2026-08-01"))
        #expect(text([rise, first]) == "Mismo precio desde ene 2026 · el costo subió 25% desde entonces")
        // The first of that day, not a dearer receiving in the afternoon.
        #expect(text([(cost: 7.5, date: created.addingTimeInterval(3 * 3600)), first]) == "Mismo precio desde ene 2026 · el costo subió 25% desde entonces")
        // A cost from before the price still wins.
        #expect(text([(cost: 5.0, date: Self.day("2025-12-01")), first]) == "Mismo precio desde ene 2026 · el costo subió 50% desde entonces")
        // From the next day on, it says nothing about when the price was set.
        #expect(text([(cost: 6.0, date: Self.day("2026-01-16")), rise]) == nil)
    }
}
