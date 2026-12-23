import Testing
@testable import FarmaciaKit

struct PriceGuardTests {
    @Test func belowCostWarnsOfALoss() {
        #expect(PriceGuard.check(new: 150, current: 180, cost: 155.10) == .belowCost(155.10))
    }

    @Test func threeTimesOrAThirdOfTheCurrentPriceLooksLikeATypo() {
        #expect(PriceGuard.check(new: 1800, current: 180, cost: 155.10) == .farFromCurrent(times: 10, higher: true))
        #expect(PriceGuard.check(new: 60, current: 180, cost: nil) == .farFromCurrent(times: 3, higher: false))
    }

    @Test func anOrdinaryChangeSaysNothing() {
        #expect(PriceGuard.check(new: 207, current: 180, cost: 155.10) == nil)
        #expect(PriceGuard.check(new: 207, current: nil, cost: nil) == nil)
        #expect(PriceGuard.check(new: 180, current: 180, cost: 190) == nil)
        #expect(PriceGuard.check(new: nil, current: 180, cost: 155) == nil)
    }
}
