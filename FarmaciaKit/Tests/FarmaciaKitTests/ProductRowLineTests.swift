import Foundation
import Testing
@testable import FarmaciaKit

// The row lines of Productos (board `Productos.dc.html`: headline() and context()).
struct ProductRowLineTests {
    private func facts(
        stock: Int = 5, price: Double = 75, cost: Double? = 41,
        expiredUnits: Int = 0, soonDays: Int? = nil, soonUnits: Int = 0,
        daysAtZero: Int? = nil, alerting: Bool = true, lostSales: Double? = nil, lostUnits: Double? = nil,
        coverDays: Int? = nil, typicalStock: Int? = nil, daysIdle: Int? = nil, marginPercent: Int? = nil,
        pauseReason: String? = nil
    ) -> ProductRowFacts {
        ProductRowFacts(
            stock: stock, price: price, cost: cost, expiredUnits: expiredUnits, soonDays: soonDays, soonUnits: soonUnits,
            daysAtZero: daysAtZero, alertsWhenOut: alerting, lostSales: lostSales, lostUnits: lostUnits,
            coverDays: coverDays, typicalStock: typicalStock, daysIdle: daysIdle, marginPercent: marginPercent,
            pauseReason: pauseReason)
    }

    @Test func expiredHeadlineCountsUnitsAndIsCritical() {
        let h = ProductRowLine.headline(.vencidos, facts(expiredUnits: 3))
        #expect(h == RowHeadline(big: "3", unit: "uds vencidas", tone: .critical))
        #expect(ProductRowLine.headline(.vencidos, facts(expiredUnits: 1)).unit == "ud vencida")
    }

    @Test func expiredContextShowsCostToOwnerAndNoMoneyToCashier() {
        let f = facts(cost: 41, expiredUnits: 3)
        #expect(ProductRowLine.context(.vencidos, f, canViewCosts: true)
            == RowContext(text: "$123.00 a costo · no vendibles", tone: .critical))
        #expect(ProductRowLine.context(.vencidos, f, canViewCosts: false)
            == RowContext(text: "No vendibles · regístralos como merma", tone: .critical))
    }

    @Test func soonToExpire() {
        let f = facts(soonDays: 12, soonUnits: 6)
        #expect(ProductRowLine.headline(.porVencer, f) == RowHeadline(big: "6", unit: "uds por vencer", tone: .caution))
        #expect(ProductRowLine.context(.porVencer, f, canViewCosts: true, now: lateDecember)
            == RowContext(text: "Vencen en enero", tone: .caution))
    }

    @Test func outOfStockAlertingShowsLostSales() {
        let f = facts(stock: 0, daysAtZero: 5, lostSales: 265.71, lostUnits: 4.2)
        #expect(ProductRowLine.headline(.sinExistencia, f) == RowHeadline(big: "5", unit: "d en cero", tone: .critical))
        #expect(ProductRowLine.context(.sinExistencia, f, canViewCosts: false)
            == RowContext(text: "Venta perdida $265.71 · ≈4 uds", tone: .critical))
    }

    @Test func outOfStockSlowMoverIsQuiet() {
        let f = facts(stock: 0, daysAtZero: 30, alerting: false)
        #expect(ProductRowLine.headline(.sinExistencia, f).tone == .neutral)
        #expect(ProductRowLine.context(.sinExistencia, f, canViewCosts: true)
            == RowContext(text: "Se vende poco · no alerta", tone: .neutral))
    }

    @Test func lostSingleUnitIsSingular() {
        let f = facts(stock: 0, daysAtZero: 1, lostSales: 62, lostUnits: 0.6)
        #expect(ProductRowLine.context(.sinExistencia, f, canViewCosts: false)?.text == "Venta perdida $62.00 · ≈1 ud")
    }

    @Test func lowStock() {
        let f = facts(stock: 3, coverDays: 6, typicalStock: 12)
        #expect(ProductRowLine.headline(.stockBajo, f) == RowHeadline(big: "6", unit: "días de venta", tone: .caution))
        #expect(ProductRowLine.headline(.stockBajo, facts(coverDays: 1)).unit == "día de venta")
        #expect(ProductRowLine.context(.stockBajo, f, canViewCosts: false)
            == RowContext(text: "Quedan 3 · normalmente tienes 12", tone: .caution))
    }

    @Test func lowStockWithoutTypicalFallsBackToCover() {
        let f = facts(stock: 3, coverDays: 6, typicalStock: nil)
        #expect(ProductRowLine.context(.stockBajo, f, canViewCosts: false)?.text == "Quedan 3 · alcanza para ~6 días")
    }

    @Test func noSalesInNinetyDays() {
        let f = facts(stock: 7, cost: 10, daysIdle: 120)
        #expect(ProductRowLine.headline(.sinVenta, f) == RowHeadline(big: "120", unit: "d sin venta", tone: .caution))
        #expect(ProductRowLine.context(.sinVenta, f, canViewCosts: true)?.text == "$70.00 detenido a costo")
        #expect(ProductRowLine.context(.sinVenta, f, canViewCosts: false)?.text == "7 uds sin moverse")
    }

    @Test func lowMargin() {
        let f = facts(price: 48, cost: 41, marginPercent: 15)
        #expect(ProductRowLine.headline(.margenBajo, f) == RowHeadline(big: "15%", unit: "", tone: .caution))
        #expect(ProductRowLine.context(.margenBajo, f, canViewCosts: true)?.text == "Costo $41.00 · precio $48.00")
    }

    @Test func pausedAndPlainRows() {
        let f = facts(price: 62, pauseReason: "Descontinuado")
        #expect(ProductRowLine.context(.pausados, f, canViewCosts: false)
            == RowContext(text: "Pausado · Descontinuado", tone: .neutral))
        #expect(ProductRowLine.headline(.pausados, f) == RowHeadline(big: "$62.00", unit: "", tone: .neutral))
        #expect(ProductRowLine.headline(nil, f) == RowHeadline(big: "$62.00", unit: "", tone: .neutral))
        #expect(ProductRowLine.context(nil, f, canViewCosts: true) == nil)
    }
}

extension ProductRowLineTests {
    @Test func expiredContextPrefersTheLotsOwnCost() {
        let f = ProductRowFacts(stock: 5, price: 75, cost: 41, expiredUnits: 3, expiredCost: 130)
        #expect(ProductRowLine.context(.vencidos, f, canViewCosts: true)?.text == "$130.00 a costo · no vendibles")
    }
}

extension ProductRowLineTests {
    @Test func linesBundleHeadlineContextAndRail() {
        let f = ProductRowFacts(stock: 0, price: 62, cost: nil, daysAtZero: 5, lostSales: 248, lostUnits: 4)
        let lines = ProductRowLine.lines(.sinExistencia, f, canViewCosts: false)
        #expect(lines?.headline.big == "5")
        #expect(lines?.context?.text == "Venta perdida $248.00 · ≈4 uds")
        #expect(lines?.rail == .critical)
        #expect(lines?.price == "$62.00")
        #expect(ProductRowLine.lines(nil, f, canViewCosts: false) == nil)
    }

    @Test func ownerSeesTheCostUnderThePriceCashierDoesNot() {
        let f = ProductRowFacts(stock: 5, price: 75, cost: 41, expiredUnits: 3)
        #expect(ProductRowLine.lines(.vencidos, f, canViewCosts: true)?.costNote == "costo $41.00")
        #expect(ProductRowLine.lines(.vencidos, f, canViewCosts: false)?.costNote == nil)
    }
}

extension ProductRowLineTests {
    @Test func aQuietRowGetsNoRail() {
        let slow = ProductRowFacts(stock: 0, price: 45, cost: nil, daysAtZero: 11, alertsWhenOut: false)
        #expect(ProductRowLine.lines(.sinExistencia, slow, canViewCosts: false)?.rail == nil)
        let alerting = ProductRowFacts(stock: 0, price: 45, cost: nil, daysAtZero: 11, lostSales: 42, lostUnits: 3)
        #expect(ProductRowLine.lines(.sinExistencia, alerting, canViewCosts: false)?.rail == .critical)
    }
}

extension ProductRowLineTests {
    @Test func oneSoonUnitExpiresInTheSingular() {
        let f = ProductRowFacts(stock: 1, price: 150, cost: 76, soonDays: 15, soonUnits: 1)
        #expect(ProductRowLine.headline(.porVencer, f).unit == "ud por vencer")
        #expect(ProductRowLine.context(.porVencer, f, canViewCosts: true, now: lateDecember)?.text == "Vence en enero")
    }
}

private let lateDecember = ISO8601DateFormatter().date(from: "2026-12-28T18:00:00Z")!
