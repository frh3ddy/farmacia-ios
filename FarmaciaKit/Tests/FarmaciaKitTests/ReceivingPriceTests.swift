import Testing
@testable import FarmaciaKit

struct ReceivingPriceTests {
    @Test("given price 25, old cost 16.50, new cost 17.90, should keep the 34% margin, rounded up to a whole peso: 28")
    func keepsMargin() {
        #expect(ReceivingPrice.keepingMargin(currentPrice: 25, oldCost: 16.50, newCost: 17.90) == 28)
    }

    @Test("given a kept margin that lands on a whole peso, should not round it up further")
    func wholeStaysWhole() {
        #expect(ReceivingPrice.keepingMargin(currentPrice: 50, oldCost: 20, newCost: 30) == 75)
        #expect(ReceivingPrice.keepingMargin(currentPrice: 100, oldCost: 50, newCost: 75) == 150)
    }

    @Test("given no current price, no old cost or no new cost, should be nil",
          arguments: [(nil, 16.50, 17.90), (25.0, nil, 17.90), (25.0, 16.50, nil)] as [(Double?, Double?, Double?)])
    func missing(price: Double?, old: Double?, new: Double?) {
        #expect(ReceivingPrice.keepingMargin(currentPrice: price, oldCost: old, newCost: new) == nil)
    }
}
