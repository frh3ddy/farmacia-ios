import Foundation
import Testing
@testable import FarmaciaKit

struct NextLotMarginTests {
    private func lot(_ cost: String, day: Double = 0, qty: Int = 5) -> BatchValuation {
        BatchValuation(batchId: cost, quantity: qty, unitCost: cost, receivedAt: Date(timeIntervalSince1970: day * 86_400))
    }

    @Test func marginAtTheLotThatLeavesFirstWhenItsCostDiffers() throws {
        let margin = try #require(NextLotMargin.make(price: 100, shownCost: 60, lots: [lot("70", day: 2), lot("80", day: 9)]))
        #expect(margin.percent == 30)
        #expect(margin.perUnit == 30)
    }

    @Test func nothingWhenThatLotCostsTheSameAsTheShownCost() {
        #expect(NextLotMargin.make(price: 100, shownCost: 70, lots: [lot("70")]) == nil)
        #expect(NextLotMargin.make(price: 100, shownCost: 70.003, lots: [lot("70")]) == nil)
    }

    @Test func emptiedLotsAreSkippedAndNoStockMeansNoLine() throws {
        let margin = try #require(NextLotMargin.make(price: 100, shownCost: 60,
                                                     lots: [lot("50", day: 1, qty: 0), lot("75", day: 2)]))
        #expect(margin.perUnit == 25)
        #expect(NextLotMargin.make(price: 100, shownCost: 60, lots: [lot("50", qty: 0)]) == nil)
        #expect(NextLotMargin.make(price: 100, shownCost: 60, lots: []) == nil)
    }

    @Test func noPriceOrNoShownCostMeansNoLine() {
        #expect(NextLotMargin.make(price: nil, shownCost: 60, lots: [lot("70")]) == nil)
        #expect(NextLotMargin.make(price: 100, shownCost: nil, lots: [lot("70")]) == nil)
    }
}
