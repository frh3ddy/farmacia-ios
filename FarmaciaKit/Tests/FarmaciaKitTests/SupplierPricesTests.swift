import Foundation
import Testing
@testable import FarmaciaKit

@Suite("SupplierPrices (Costos y proveedores)")
struct SupplierPricesTests {
    private let zone = TimeZone(identifier: "America/Mexico_City")!

    private func date(_ day: String) -> Date { LocalDay.date(from: day, timeZone: zone)! }

    private func record(_ id: String, _ cost: Double, _ day: String, _ source: String = "INVENTORY_UPDATE",
                        isCurrent: Bool = false) -> SupplierPrices.Record {
        .init(id: id, cost: cost, date: date(day), source: source, isCurrent: isCurrent)
    }

    private func rows(_ suppliers: [SupplierPrices.Supplier], price: Double? = 180) -> [SupplierPrices.Row] {
        SupplierPrices.rows(suppliers, price: price, now: date("2026-11-23"), timeZone: zone)
    }

    private var aspirina: [SupplierPrices.Supplier] {
        [.init(id: "c", name: "Center", cost: 165.5, isPreferred: false, records: [record("c1", 165.5, "2026-05-12", "MIGRATION", isCurrent: true)]),
         .init(id: "g", name: "Gil", cost: 160, isPreferred: false, records: [record("g1", 160, "2026-07-31", "MIGRATION_HISTORY", isCurrent: true)]),
         .init(id: "m", name: "Moscoso", cost: 155.1, isPreferred: true, records: [
            record("m3", 155.1, "2026-11-10", isCurrent: true), record("m2", 152.56, "2026-11-02"), record("m1", 150, "2026-07-31", "MIGRATION")])]
    }

    @Test("From cheapest to dearest; equal costs, the preferred one first")
    func order() {
        #expect(rows(aspirina).map(\.name) == ["Moscoso", "Gil", "Center"])
        let tied = rows([.init(id: "a", name: "A", cost: 10, isPreferred: false, records: []),
                         .init(id: "b", name: "B", cost: 10, isPreferred: true, records: [])])
        #expect(tied.map(\.name) == ["B", "A"])
        // Costs that read the same are the same: a fraction of a cent doesn't put one first.
        let almost = rows([.init(id: "a", name: "A", cost: 140.886, isPreferred: false, records: []),
                           .init(id: "b", name: "B", cost: 140.89, isPreferred: true, records: [])])
        #expect(almost.map(\.name) == ["B", "A"])
        #expect(almost.map(\.comparison) == ["22% margen", "22% margen"])
    }

    @Test("Each row says how much more than the cheapest it costs, and its margin")
    func comparison() {
        #expect(rows(aspirina).map(\.comparison) == ["14% margen", "+$4.90 · 11% margen", "+$10.40 · 8% margen"])
    }

    @Test("Without a price there is no margin")
    func noPrice() {
        let result = rows(aspirina, price: nil)
        #expect(result.map(\.comparison) == ["", "+$4.90", "+$10.40"])
        #expect(result.map(\.isLowMargin) == [false, false, false])
    }

    @Test("Under 20% is a low margin; 20% isn't")
    func lowMargin() {
        let result = rows([.init(id: "a", name: "A", cost: 80, isPreferred: false, records: []),
                           .init(id: "b", name: "B", cost: 80.5, isPreferred: false, records: [])], price: 100)
        #expect(result.map(\.isLowMargin) == [false, true])
    }

    @Test("given a store that asks for 30%, a 25% margin should be low")
    func storeLimit() {
        let supplier = SupplierPrices.Supplier(id: "a", name: "A", cost: 75, isPreferred: false, records: [])
        #expect(SupplierPrices.rows([supplier], price: 100).map(\.isLowMargin) == [false])
        #expect(SupplierPrices.rows([supplier], price: 100, lowMarginPct: 30).map(\.isLowMargin) == [true])
    }

    @Test("Each row says where its cost comes from, when, and how many records it has")
    func origin() {
        #expect(rows(aspirina).map(\.origin) == ["última recepción 10 nov · 3 registros",
                                                 "costo de migración · 31 jul · 1 registro",
                                                 "costo de migración · 12 may · 1 registro · hace 6 meses"])
    }

    @Test("A cost is old from six months on", arguments: [
        ("2026-05-24", false, ""), ("2026-05-23", true, " · hace 6 meses"),
        ("2025-11-23", true, " · hace 1 año"), ("2024-10-01", true, " · hace 2 años"),
    ])
    func old(day: String, isOld: Bool, suffix: String) throws {
        let row = try #require(rows([.init(id: "a", name: "A", cost: 1, isPreferred: false,
                                           records: [record("r", 1, day, isCurrent: true)])]).first)
        #expect(row.isOld == isOld)
        #expect(row.origin.hasSuffix("1 registro\(suffix)"))
    }

    @Test("A cost typed by hand, an unknown source and no records say so")
    func otherOrigins() {
        let result = rows([
            .init(id: "a", name: "A", cost: 1, isPreferred: false, records: [record("r", 1, "2026-11-01", "MANUAL", isCurrent: true)]),
            .init(id: "b", name: "B", cost: 2, isPreferred: false, records: [record("s", 2, "2026-11-01", "SOMETHING_NEW", isCurrent: true)]),
            .init(id: "c", name: "C", cost: 3, isPreferred: false, records: []),
            .init(id: "d", name: "D", cost: 4, isPreferred: false, records: [record("q", 4, "2026-11-01", "QUOTE", isCurrent: true)]),
        ])
        #expect(result.map(\.origin) == ["capturado a mano · 1 nov · 1 registro", "otro · 1 nov · 1 registro", "sin historial", "cotización · 1 nov · 1 registro"])
    }

    @Test("The history goes newest first, each cost against the one before it")
    func history() {
        let history = rows(aspirina)[0].history
        #expect(history.map(\.date) == ["10 nov", "2 nov", "31 jul"])
        #expect(history.map(\.kind) == ["recepción", "recepción", "migración"])
        #expect(history.map(\.change) == ["▲ $2.54", "▲ $2.56", nil])
        #expect(history.map(\.isRise) == [true, true, false])
    }

    @Test("A cost that fell points down; the same cost shows no change")
    func fallsAndTies() {
        let history = rows([.init(id: "a", name: "A", cost: 8, isPreferred: false, records: [
            record("1", 8, "2026-08-01"), record("3", 8, "2026-10-01", isCurrent: true), record("0", 10, "2026-07-01")])])[0].history
        #expect(history.map(\.change) == [nil, "▼ $2.00", nil])
        #expect(history.map(\.isRise) == [false, false, false])
    }

    @Test("The origin is the current record's, even when another one is newer")
    func currentRecord() {
        let row = rows([.init(id: "a", name: "A", cost: 9, isPreferred: false, records: [
            record("new", 10, "2026-11-10"), record("now", 9, "2026-11-02", "MANUAL", isCurrent: true)])])[0]
        #expect(row.origin == "capturado a mano · 2 nov · 2 registros")
    }

    @Test("Each supplier offers the preferred mark that fits it; one that no longer sells the product, none")
    func preferredMark() {
        func one(_ preferred: Bool, _ byHand: Bool?, listed: Bool = true) -> SupplierPrices.Row {
            rows([.init(id: "a", name: "A", cost: 10, isPreferred: preferred, isByHand: byHand, isListed: listed, records: [])])[0]
        }
        #expect(one(false, false).action == .mark && one(false, false).markNote == nil)
        #expect(one(true, false).action == .keep)
        #expect(one(true, false).markNote == "Lo es por la última recepción: cambia al recibir de otro.")
        #expect(one(true, true).action == .unmark)
        #expect(one(true, true).markNote == "Marcado a mano: sigue aunque recibas de otro.")
        #expect(one(false, nil).action == nil) // a server without the routes
        #expect(one(false, false, listed: false).action == nil)
        #expect([SupplierPrices.Action.mark, .keep, .unmark].map(\.title) == ["Marcar como preferido", "Dejar como preferido", "Quitar la marca"])
    }

    @Test("A quote needs a supplier and a cost; for one that already sells it, says what changes")
    func quote() {
        let listed = ["gil": 157.29]
        #expect(SupplierQuote(supplierId: nil, cost: 10).missing == "Elige un proveedor")
        #expect(SupplierQuote(supplierId: "gil", cost: nil).missing == "Escribe el costo")
        #expect(SupplierQuote(supplierId: "gil", cost: 0).missing == "Escribe el costo")
        #expect(SupplierQuote(supplierId: "gil", cost: 150).missing == nil)
        #expect(SupplierQuote(supplierId: "gil", cost: 150).notice(listed: listed) == "Ya lo vende: su costo pasa de $157.29 a $150.00.")
        #expect(SupplierQuote(supplierId: "gil", cost: nil).notice(listed: listed) == "Ya lo vende a $157.29.")
        #expect(SupplierQuote(supplierId: "gil", cost: 157.29).notice(listed: listed) == "Ya lo vende a $157.29.")
        #expect(SupplierQuote(supplierId: "otro", cost: 150).notice(listed: listed) == nil)
    }
}
