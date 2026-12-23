import Foundation
import Testing
@testable import FarmaciaKit

struct DetailSignalsTests {
    @Test func aLotShowsHowItsCostMovedAgainstTheOneBefore() {
        #expect(LotCostDelta.between(previous: "148.20", cost: "152.56") == .init(text: "▲ $4.36", tone: .critical))
        #expect(LotCostDelta.between(previous: "152.56", cost: "150") == .init(text: "▼ $2.56", tone: .positive))
        #expect(LotCostDelta.between(previous: "152.56", cost: "152.560") == nil)
        #expect(LotCostDelta.between(previous: nil, cost: "152.56") == nil)
    }

    @Test func stockThatHasNotSoldInOverThirtyDaysIsStale() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func days(_ n: Double) -> Date { now.addingTimeInterval(-n * 86_400) }
        #expect(StaleStock.isStale(quantity: 3, lastSoldAt: days(31), now: now))
        #expect(!StaleStock.isStale(quantity: 3, lastSoldAt: days(30), now: now))
        #expect(!StaleStock.isStale(quantity: 0, lastSoldAt: days(90), now: now))
        #expect(!StaleStock.isStale(quantity: 3, lastSoldAt: nil, now: now))
    }
}

struct SellablePaceTests {
    @Test func expiredUnitsReplaceTheDaysOfCoverWithWhatCanBeSold() {
        #expect(StockPace.text(stock: 18, perDay: 1, expired: 6) == "~1/día · 12 vendibles")
        #expect(StockPace.text(stock: 18, perDay: 1, expired: 0) == "~1/día · cubre 18 d")
        #expect(StockPace.text(stock: 18, perDay: nil, expired: 6) == "12 vendibles")
        #expect(StockPace.text(stock: 4, perDay: 1, expired: 9) == "~1/día · 0 vendibles")
    }
}
