import Foundation
import Testing
@testable import FarmaciaKit

/// The one cost per unit the product detail shows (and its margin uses), with where it came from.
struct UnitCostTests {
    let nov1 = Date(timeIntervalSince1970: 1_793_000_000)

    func supplier(_ id: String, cost: Double, preferred: Bool = false, lastPurchase: Date? = nil) -> UnitCost.Supplier {
        supplier(id, cost: cost, preferred: preferred, records: lastPurchase.map { [.init(cost: cost, date: $0, source: "INVENTORY_UPDATE")] } ?? [])
    }

    func supplier(_ id: String, cost: Double, preferred: Bool = false, listed: Bool = true, records: [UnitCost.Record]) -> UnitCost.Supplier {
        .init(id: id, name: id.capitalized, cost: cost, isPreferred: preferred, isListed: listed, records: records)
    }

    func record(_ cost: Double, day: Double, _ source: String = "INVENTORY_UPDATE") -> UnitCost.Record {
        .init(cost: cost, date: nov1.addingTimeInterval(day * 86400), source: source)
    }

    @Test("a quote from the supplier of the last purchase leaves the cost at what was paid")
    func quoteIsNotPaid() throws {
        let pick = try #require(UnitCost.pick(
            suppliers: [supplier("simi", cost: 120, preferred: true, records: [record(120, day: 5, "QUOTE"), record(98, day: 0)])], averageCost: 105))
        #expect(pick.cost == 98)
        #expect(pick.source == .supplier(name: "Simi", lastPurchase: nov1))
    }

    @Test("a supplier marked by hand doesn't set the cost: the last purchase does, also from one no longer listed")
    func markDoesNotSetCost() throws {
        let simi = supplier("simi", cost: 98, preferred: true, records: [record(98, day: 0)])
        #expect(UnitCost.pick(suppliers: [simi, supplier("fanasa", cost: 110, records: [record(110, day: 3)])], averageCost: nil)?.cost == 110)
        let gone = try #require(UnitCost.pick(suppliers: [simi, supplier("fanasa", cost: 90, listed: false, records: [record(90, day: 3)])], averageCost: nil))
        #expect(gone.cost == 90)
        #expect(gone.showsAllSuppliers)
        #expect(UnitCost.pick(suppliers: [simi, supplier("gone", cost: 90, listed: false, records: [record(90, day: -3)])], averageCost: nil)?.isBestPrice == false)
    }

    @Test("a quote on a product never bought from a supplier keeps the average, or no cost at all")
    func onlyQuotes() {
        let quoted = [supplier("simi", cost: 120, preferred: true, records: [record(120, day: 5, "QUOTE")])]
        #expect(UnitCost.pick(suppliers: quoted, averageCost: 105)?.source == .average)
        #expect(UnitCost.pick(suppliers: quoted, averageCost: nil) == nil)
    }

    @Test("a corrected purchase counts at its new cost, and doesn't become the last purchase")
    func corrected() {
        let simi = supplier("simi", cost: 95, records: [record(95, day: 5, "MANUAL"), record(98, day: 0)])
        #expect(UnitCost.pick(suppliers: [simi], averageCost: nil)?.cost == 95)
        #expect(UnitCost.pick(suppliers: [simi, supplier("fanasa", cost: 110, records: [record(110, day: 3)])], averageCost: nil)?.cost == 110)
    }

    @Test("without purchases: the newest cost on record, and the preferred one on a tie")
    func migration() {
        let fanasa = supplier("fanasa", cost: 90, records: [record(90, day: 0, "MIGRATION")])
        #expect(UnitCost.pick(suppliers: [fanasa, supplier("simi", cost: 98, preferred: true, records: [record(98, day: 0, "MIGRATION")])], averageCost: nil)?.cost == 98)
        #expect(UnitCost.pick(suppliers: [supplier("simi", cost: 98, preferred: true, records: [record(98, day: -9, "MIGRATION")]), fanasa], averageCost: nil)?.cost == 90)
    }

    @Test("the cost paid before the current one skips quotes")
    func previous() {
        let simi = supplier("simi", cost: 130, records: [record(130, day: 9, "QUOTE"), record(98, day: 5), record(97, day: 4, "QUOTE"), record(80, day: 0)])
        #expect(UnitCost.pick(suppliers: [simi], averageCost: nil)?.previousCost == 80)
    }

    @Test("given a preferred supplier at 98 and average 105, should pick 98 from that supplier")
    func preferredWins() throws {
        let pick = try #require(UnitCost.pick(
            suppliers: [supplier("fanasa", cost: 90), supplier("simi", cost: 98, preferred: true, lastPurchase: nov1)],
            averageCost: 105))
        #expect(pick.cost == 98)
        #expect(pick.source == .supplier(name: "Simi", lastPurchase: nov1))
    }

    @Test("given no preferred supplier, should pick the first one (as the header did)")
    func firstWithoutPreferred() throws {
        let pick = try #require(UnitCost.pick(suppliers: [supplier("simi", cost: 98), supplier("fanasa", cost: 90)], averageCost: nil))
        #expect(pick.cost == 98)
    }

    @Test("given no suppliers, should fall back to the average cost")
    func averageFallback() throws {
        let pick = try #require(UnitCost.pick(suppliers: [], averageCost: 105))
        #expect(pick.cost == 105)
        #expect(pick.source == .average)
        #expect(pick.isBestPrice == false)
    }

    @Test("given no suppliers and no average, should be nil")
    func nothing() {
        #expect(UnitCost.pick(suppliers: [], averageCost: nil) == nil)
    }

    @Test("given one supplier, should hide the all-suppliers link and the best-price badge")
    func singleSupplier() throws {
        let pick = try #require(UnitCost.pick(suppliers: [supplier("simi", cost: 98)], averageCost: nil))
        #expect(pick.showsAllSuppliers == false)
        #expect(pick.isBestPrice == false)
    }

    @Test("given the picked supplier is the cheapest of two, should mark it best price")
    func bestPrice() throws {
        let cheapest = try #require(UnitCost.pick(
            suppliers: [supplier("simi", cost: 98, preferred: true), supplier("fanasa", cost: 110)], averageCost: nil))
        #expect(cheapest.isBestPrice)
        #expect(cheapest.showsAllSuppliers)
        let dearer = try #require(UnitCost.pick(
            suppliers: [supplier("simi", cost: 120, preferred: true), supplier("fanasa", cost: 110)], averageCost: nil))
        #expect(dearer.isBestPrice == false)
    }
}
