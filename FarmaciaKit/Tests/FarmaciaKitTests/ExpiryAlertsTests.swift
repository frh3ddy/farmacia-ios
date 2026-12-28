import Foundation
import Testing
@testable import FarmaciaKit

/// Alertas → Vencidos y por vencer: one row per product, lots split by day, not by the server's flag.
struct ExpiryAlertsTests {
    private let mx = TimeZone(identifier: "America/Mexico_City")!
    private func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
    private var now: Date { at("2026-11-23T20:00:00Z") }

    private func lot(_ quantity: Int, _ day: String, cost: Double? = 10, isExpired: Bool = false) -> ExpiringBatchInfo {
        ExpiringBatchInfo(batchId: UUID().uuidString, quantity: quantity, unitCost: cost, cashValue: cost.map { $0 * Double(quantity) },
                          expiryDate: at("\(day)T18:00:00Z"), daysUntilExpiry: 0, isExpired: isExpired, batchNumber: nil, supplierName: nil, receivedAt: now)
    }
    private func product(_ id: String, _ lots: [ExpiringBatchInfo]) -> ExpiringProduct {
        ExpiringProduct(productId: id, productName: id.uppercased(), sku: nil, totalUnits: 0, totalCashAtRisk: nil, batchCount: lots.count,
                        expiredCount: 0, soonestExpiryDate: now, soonestDaysUntilExpiry: 0, severity: "HIGH", batches: lots)
    }
    private func alerts(_ products: ExpiringProduct..., on moment: String? = nil) -> ExpiryAlerts {
        ExpiryAlerts(products: products, now: moment.map(at) ?? now, timeZone: mx)
    }

    @Test("given an expired lot and a later one of the same product, should put each in its section and count the product once")
    func split() {
        let a = alerts(product("a", [lot(3, "2026-10-31"), lot(6, "2026-12-11")]))
        #expect(a.expired.map(\.units) == [3])
        #expect(a.lastChance.map(\.units) == [6])
        #expect(a.productCount == 1)
    }

    @Test("a lot counts as expired from its expiry day")
    func today() {
        #expect(alerts(product("a", [lot(1, "2026-11-23")])).expired.count == 1)
        #expect(alerts(product("a", [lot(1, "2026-11-24")])).lastChance.first?.days == 1)
    }

    @Test("the one that expires first goes first; empty lots don't count")
    func order() {
        let a = alerts(product("late", [lot(1, "2027-01-20")]), product("early", [lot(1, "2026-12-01")]), product("empty", [lot(0, "2026-12-01")]))
        #expect(a.soon.map(\.productId) == ["late"])
        #expect(a.lastChance.map(\.productId) == ["early"])
    }

    @Test("given lots of four printed months on 28 Dec, should split them by what to do",
          arguments: [("2026-12-01", 0), ("2027-01-01", 1), ("2027-02-01", 2), ("2027-03-01", 2)])
    func sections(day: String, section: Int) {
        let a = alerts(product("a", [lot(1, day)]), on: "2026-12-28T18:00:00Z")
        #expect([a.expired, a.lastChance, a.soon].map(\.count) == (0..<3).map { $0 == section ? 1 : 0 })
    }

    @Test("given 1 January, should move each month up one section, on the store's day")
    func newMonth() {
        let january = product("a", [lot(1, "2027-01-01")]), february = product("b", [lot(1, "2027-02-01")])
        let lateEve = alerts(january, february, on: "2027-01-01T05:30:00Z") // 31 Dec, 23:30 in Mexico City
        #expect(lateEve.lastChance.map(\.productId) == ["a"])
        #expect(lateEve.soon.map(\.productId) == ["b"])
        let newYear = alerts(january, february, on: "2027-01-01T06:30:00Z")
        #expect(newYear.expired.map(\.productId) == ["a"])
        #expect(newYear.lastChance.map(\.productId) == ["b"])
    }

    @Test("given a full date later this month, should be the last chance, not expired")
    func laterThisMonth() {
        let a = alerts(product("a", [lot(1, "2026-12-20")]), on: "2026-12-10T18:00:00Z")
        #expect(a.expired.isEmpty)
        #expect(a.lastChance.first?.detail == "1 ud · vence este mes")
    }

    @Test("given a lot four months ahead, should not list it")
    func tooFar() {
        let a = alerts(product("a", [lot(1, "2027-04-01")]), on: "2026-12-31T18:00:00Z")
        #expect(a.productCount == 0)
        #expect(a.summary == "")
    }

    @Test("given any day, the window should reach the 1st of the third month ahead", arguments: ["2026-06-01", "2026-07-01", "2026-12-01"])
    func window(today: String) {
        let start = at("\(today)T18:00:00Z")
        let third = Calendar(identifier: .gregorian).date(byAdding: .month, value: 3, to: start)!
        #expect(Expiry.daysUntil(third, now: start, timeZone: mx) <= ExpiryAlerts.windowDays)
    }

    @Test("within a month, should put the most money first; units for a cashier")
    func moneyFirst() {
        let a = alerts(product("a", [lot(1, "2027-01-01", cost: 5)]), product("b", [lot(1, "2027-01-01", cost: 90)]), product("c", [lot(9, "2027-02-01", cost: 50)]))
        #expect(a.soon.map(\.productId) == ["b", "a", "c"])
        let cashier = alerts(product("a", [lot(1, "2027-01-01", cost: nil)]), product("b", [lot(4, "2027-01-01", cost: nil)]))
        #expect(cashier.soon.map(\.productId) == ["b", "a"])
    }

    @Test("should show only the sections with lots, in order, each with what to do")
    func advice() {
        let a = alerts(product("a", [lot(1, "2026-11-01"), lot(1, "2026-12-01"), lot(1, "2027-01-01")]))
        #expect(a.sections.map(\.title) == ["Retirar", "Última oportunidad", "Vender pronto"])
        #expect(a.sections.map(\.tone) == [.critical, .caution, .caution])
        #expect(a.sections[1].advice.contains("30–50% de descuento"))
        #expect(a.sections[2].advice.contains("15–20% de descuento"))
        #expect(alerts(product("a", [lot(1, "2026-12-01")])).sections.map(\.title) == ["Última oportunidad"])
    }

    @Test("the summary adds what to pull and its cost, and what expires next")
    func summary() {
        let a = alerts(product("a", [lot(3, "2026-10-01", cost: 41)]), product("b", [lot(2, "2026-12-01"), lot(9, "2027-01-01")]), product("c", [lot(4, "2026-12-01")]))
        #expect(a.summary == "3 uds por retirar · $123.00 a costo · 6 vencen en diciembre")
        #expect(alerts(product("a", [lot(1, "2027-01-01")])).summary == "1 vence en enero")
        #expect(alerts(product("a", [lot(1, "2026-10-01")])).summary == "1 ud por retirar · $10.00 a costo")
    }

    @Test("given a cashier's lots without cost, should show units and no money")
    func cashier() {
        let a = alerts(product("a", [lot(3, "2026-10-31", cost: nil)]))
        #expect(a.summary == "3 uds por retirar")
        #expect(a.expired[0].cash == nil)
        #expect(a.expired[0].figure == "3 uds")
        #expect(a.expired[0].figureNote == nil)
    }

    @Test("a row says units and the printed month, with no day count",
          arguments: [("2026-12-01", "2 uds · vence en diciembre"), ("2027-01-01", "2 uds · vence en enero"), ("2026-11-01", "2 uds · vence este mes"),
                      ("2026-11-20", "2 uds · venció este mes"), ("2026-10-01", "2 uds · venció en octubre"), ("2025-12-01", "2 uds · venció en diciembre de 2025"),
                      ("2025-11-01", "2 uds · venció en noviembre de 2025")])
    func rowText(day: String, detail: String) {
        let a = alerts(product("a", [lot(2, day)]))
        #expect((a.expired + a.lastChance + a.soon).map(\.detail) == [detail])
    }

    @Test("given several lots, should say the month, or the first one's when they differ")
    func severalLots() {
        #expect(alerts(product("a", [lot(2, "2027-01-01"), lot(4, "2027-01-01")])).soon[0].detail == "6 uds en 2 lotes · vencen en enero")
        #expect(alerts(product("a", [lot(2, "2027-01-01"), lot(4, "2027-02-01")])).soon[0].detail == "6 uds en 2 lotes · el primero vence en enero")
        #expect(alerts(product("a", [lot(2, "2026-09-01"), lot(4, "2026-10-01")])).expired[0].detail == "6 uds en 2 lotes · el primero venció en septiembre")
        #expect(alerts(product("a", [lot(2, "2026-10-01"), lot(4, "2026-10-01")])).expired[0].detail == "6 uds en 2 lotes · vencieron en octubre")
    }

    @Test("a row's figure is its cost")
    func figure() {
        let a = alerts(product("a", [lot(6, "2027-01-01")]))
        #expect(a.soon[0].figure == "$60.00")
        #expect(a.soon[0].figureNote == "a costo")
    }
}
