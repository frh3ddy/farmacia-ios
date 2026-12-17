import Foundation
import Testing
@testable import FarmaciaKit

// From a product row, its stockAlert and its expiring lots to the facts and active states of a row.
struct ProductRowFactsTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func daysAgo(_ n: Int) -> Date { now.addingTimeInterval(-Double(n) * 86_400) }

    private func build(
        stock: Int = 5, price: Double = 100, cost: Double? = 60, alert: StockAlert? = nil, lots: [RowLot] = []
    ) -> ProductRowBuild {
        ProductRowFactsBuilder.build(.init(stock: stock, price: price, cost: cost, alert: alert, lots: lots, now: now))
    }

    @Test func expiredLotsAddUpUnitsAndTheirOwnCost() {
        let b = build(lots: [
            RowLot(quantity: 2, unitCost: 40, daysUntilExpiry: -3, isExpired: true),
            RowLot(quantity: 1, unitCost: 50, daysUntilExpiry: -40, isExpired: true),
            RowLot(quantity: 9, unitCost: 40, daysUntilExpiry: 200, isExpired: false),
        ])
        #expect(b.facts.expiredUnits == 3)
        #expect(b.facts.expiredCost == 130)
        #expect(b.active.contains(.vencidos))
        #expect(!b.active.contains(.porVencer))
    }

    @Test func soonIsTheSoonestDateWithinSixtyDays() {
        let b = build(lots: [
            RowLot(quantity: 4, unitCost: nil, daysUntilExpiry: 12, isExpired: false),
            RowLot(quantity: 2, unitCost: nil, daysUntilExpiry: 12, isExpired: false),
            RowLot(quantity: 7, unitCost: nil, daysUntilExpiry: 30, isExpired: false),
            RowLot(quantity: 9, unitCost: nil, daysUntilExpiry: 75, isExpired: false),
        ])
        #expect(b.facts.soonDays == 12)
        #expect(b.facts.soonUnits == 6)
        #expect(b.active.contains(.porVencer))
    }

    @Test func aLotBeyondSixtyDaysIsNotSoon() {
        let b = build(lots: [RowLot(quantity: 9, unitCost: nil, daysUntilExpiry: 75, isExpired: false)])
        #expect(b.facts.soonDays == nil)
        #expect(!b.active.contains(.porVencer))
    }

    @Test func outOfStockCountsDaysAndLostSalesFromTheRate() {
        let alert = StockAlert(level: .out, zeroSince: daysAgo(5), rate: 0.8)
        let b = build(stock: 0, price: 62, alert: alert)
        #expect(b.facts.daysAtZero == 5)
        #expect(b.facts.alertsWhenOut)
        #expect(abs((b.facts.lostUnits ?? 0) - 4) < 0.001)
        #expect(abs((b.facts.lostSales ?? 0) - 248) < 0.001)
        #expect(b.active.contains(.sinExistencia))
    }

    @Test func aSlowMoverAtZeroDoesNotAlert() {
        let b = build(stock: 0, alert: StockAlert(level: .none, zeroSince: daysAgo(30), rate: 0))
        #expect(!b.facts.alertsWhenOut)
        #expect(b.facts.lostSales == nil)
        #expect(b.active.contains(.sinExistencia))
    }

    @Test func pausedIsNotOutOfStockAndKeepsItsReason() {
        let alert = StockAlert(level: .none, paused: true, pauseReason: .slowMover, zeroSince: daysAgo(9))
        let b = build(stock: 0, alert: alert)
        #expect(b.active == [.pausados])
        #expect(b.facts.pauseReason == "Se vende poco")
    }

    @Test func lowStockUsesCoverDaysFromTheRate() {
        let b = build(stock: 3, alert: StockAlert(level: .low, rate: 0.5))
        #expect(b.facts.coverDays == 6)
        #expect(b.active.contains(.stockBajo))
    }

    @Test func noRateMeansNoCoverDays() {
        #expect(build(stock: 3, alert: StockAlert(level: .low, rate: nil)).facts.coverDays == nil)
        #expect(build(stock: 3, alert: StockAlert(level: .low, rate: 0)).facts.coverDays == nil)
    }

    @Test func ninetyDaysWithoutASaleIsAtRiskOnlyWithStock() {
        let idle = StockAlert(level: .none, rate: 0, lastSoldAt: daysAgo(120))
        let b = build(stock: 7, alert: idle)
        #expect(b.facts.daysIdle == 120)
        #expect(b.active.contains(.sinVenta))
        #expect(!build(stock: 0, alert: idle).active.contains(.sinVenta))
        #expect(!build(stock: 7, alert: StockAlert(level: .none, lastSoldAt: daysAgo(89))).active.contains(.sinVenta))
        #expect(!build(stock: 7, alert: StockAlert(level: .none)).active.contains(.sinVenta))
    }

    @Test func marginBelowTheStoreLimitIsLowMargin() {
        let b = build(price: 48, cost: 41)
        #expect(b.facts.marginPercent == 15)
        #expect(b.active.contains(.margenBajo))
        #expect(!build(price: 100, cost: 60).active.contains(.margenBajo))
        #expect(build(price: 100, cost: nil).facts.marginPercent == nil)
    }

    @Test func aHealthyProductHasNoStates() {
        #expect(build(alert: StockAlert(level: .none, rate: 1, lastSoldAt: daysAgo(2))).active.isEmpty)
    }
}

struct StockAlertTypicalOnHandTests {
    @Test func decodesTypicalOnHandAndToleratesItsAbsence() throws {
        let with = #"{"level":"low","typicalOnHand":12}"#.data(using: .utf8)!
        let without = #"{"level":"low"}"#.data(using: .utf8)!
        let null = #"{"level":"low","typicalOnHand":null}"#.data(using: .utf8)!
        #expect(try JSONDecoder().decode(StockAlert.self, from: with).typicalOnHand == 12)
        #expect(try JSONDecoder().decode(StockAlert.self, from: without).typicalOnHand == nil)
        #expect(try JSONDecoder().decode(StockAlert.self, from: null).typicalOnHand == nil)
    }

    @Test func rowFactsCarryItForTheLowStockLine() {
        let alert = StockAlert(level: .low, rate: 0.5, typicalOnHand: 12)
        let b = ProductRowFactsBuilder.build(.init(stock: 3, price: 10, cost: 5, alert: alert, lots: [], now: Date()))
        #expect(b.facts.typicalStock == 12)
        #expect(ProductRowLine.context(.stockBajo, b.facts, canViewCosts: false)?.text == "Quedan 3 · normalmente tienes 12")
    }
}
