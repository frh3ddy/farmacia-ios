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
    private func alerts(_ products: ExpiringProduct...) -> ExpiryAlerts { ExpiryAlerts(products: products, now: now, timeZone: mx) }

    @Test("given an expired lot and a later one of the same product, should put each in its section and count the product once")
    func split() {
        let a = alerts(product("a", [lot(3, "2026-10-31"), lot(6, "2026-12-11")]))
        #expect(a.expired.map(\.units) == [3])
        #expect(a.soon.map(\.units) == [6])
        #expect(a.productCount == 1)
    }

    @Test("a lot counts as expired from its expiry day")
    func today() {
        #expect(alerts(product("a", [lot(1, "2026-11-23")])).expired.count == 1)
        #expect(alerts(product("a", [lot(1, "2026-11-24")])).soon.first?.days == 1)
    }

    @Test("the one that expires first goes first; empty lots don't count")
    func order() {
        let a = alerts(product("late", [lot(1, "2027-01-20")]), product("early", [lot(1, "2026-12-01")]), product("empty", [lot(0, "2026-12-01")]))
        #expect(a.soon.map(\.productId) == ["early", "late"])
    }

    @Test("the summary adds expired units and their cost, and what expires next")
    func summary() {
        let a = alerts(product("a", [lot(3, "2026-10-31", cost: 41)]), product("b", [lot(6, "2026-12-11"), lot(9, "2027-01-20")]))
        #expect(a.summary == "3 uds vencidas · $123.00 a costo · 6 vencen en 18 d")
        #expect(alerts(product("a", [lot(1, "2026-11-24")])).summary == "1 vence en 1 d")
        #expect(alerts(product("a", [lot(1, "2026-10-31")])).summary == "1 ud vencida · $10.00 a costo")
    }

    @Test("given a cashier's lots without cost, should show units and no money")
    func cashier() {
        let a = alerts(product("a", [lot(3, "2026-10-31", cost: nil)]))
        #expect(a.summary == "3 uds vencidas")
        #expect(a.expired[0].cash == nil)
        #expect(a.expired[0].figure == "3 uds")
        #expect(a.expired[0].figureNote == nil)
    }

    @Test("a row says units, lots and the day")
    func rowText() {
        let a = alerts(product("a", [lot(3, "2026-10-31")]), product("b", [lot(2, "2026-12-11"), lot(4, "2027-01-20")]))
        #expect(a.expired[0].detail == "3 uds · venció el \(Expiry.display(at("2026-10-31T18:00:00Z")))")
        #expect(a.soon[0].detail == "6 uds en 2 lotes · vence el \(Expiry.display(at("2026-12-11T18:00:00Z"))), en 18 días")
        #expect(a.soon[0].figure == "$60.00")
        #expect(a.soon[0].figureNote == "a costo")
    }
}
