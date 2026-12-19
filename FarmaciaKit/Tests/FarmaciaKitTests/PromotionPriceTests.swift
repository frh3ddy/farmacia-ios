import Testing
@testable import FarmaciaKit

struct PromotionPriceTests {
    @Test func tenPercentOffRoundedDownToAWholePeso() {
        #expect(PromotionPrice.suggested(price: 90, cost: 56.43) == 81)
        #expect(PromotionPrice.suggested(price: 105, cost: 28.46) == 94)  // 94.5 → 94
    }

    @Test func neverBelowTheCost() {
        #expect(PromotionPrice.suggested(price: 100, cost: 95) == nil)   // 90 < 95
        #expect(PromotionPrice.suggested(price: 100, cost: 90) == 90)    // at cost is allowed
    }

    @Test func withoutCostItStillSuggests() {
        #expect(PromotionPrice.suggested(price: 200, cost: nil) == 180)
    }

    @Test func nothingForNoPriceOrATooSmallOne() {
        #expect(PromotionPrice.suggested(price: nil, cost: 10) == nil)
        #expect(PromotionPrice.suggested(price: 0, cost: nil) == nil)
        #expect(PromotionPrice.suggested(price: 1, cost: nil) == nil)    // 0.9 → 0, not a price
    }
}
