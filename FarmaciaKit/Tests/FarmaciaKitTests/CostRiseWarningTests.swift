import Testing
@testable import FarmaciaKit

struct CostRiseWarningTests {
    @Test func warnsWhenTheCostRoseAndTheMarginIsUnderTheThreshold() {
        // price 100, cost 85 → 15% margin, under 20%; the cost was 80
        #expect(CostRiseWarning.isActive(price: 100, cost: 85, previousCost: 80))
    }

    @Test func quietWhenTheMarginIsHealthy() {
        #expect(!CostRiseWarning.isActive(price: 100, cost: 60, previousCost: 55))
    }

    @Test func quietWhenTheCostDidNotRise() {
        #expect(!CostRiseWarning.isActive(price: 100, cost: 85, previousCost: 85))
        #expect(!CostRiseWarning.isActive(price: 100, cost: 85, previousCost: 90))
        #expect(!CostRiseWarning.isActive(price: 100, cost: 85, previousCost: nil))
    }

    @Test func theStoresThresholdDecides() {
        // 25% margin: fine at the default 20%, low if the store set 30%
        #expect(!CostRiseWarning.isActive(price: 100, cost: 75, previousCost: 70))
        #expect(CostRiseWarning.isActive(price: 100, cost: 75, previousCost: 70, lowMarginPct: 30))
    }

    @Test func noPriceMeansNoWarning() {
        #expect(!CostRiseWarning.isActive(price: nil, cost: 85, previousCost: 80))
        #expect(!CostRiseWarning.isActive(price: 0, cost: 85, previousCost: 80))
    }
}
