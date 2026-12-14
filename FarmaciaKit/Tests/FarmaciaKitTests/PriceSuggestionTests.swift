import Testing
@testable import FarmaciaKit

struct PriceSuggestionTests {
    @Test("given cost 12 and 30%, should round up to a whole peso: 18 (17.14 exact)")
    func thirtyPercent() {
        #expect(PriceSuggestion.price(cost: 12, marginPercent: 30) == 18)
    }

    @Test("given a result with centavos, should always go up to the next peso, never to a 50¢ step",
          arguments: [(10.0, 30.0, 15.0), (16.5, 34.0, 25.0), (17.9, 34.0, 28.0), (11.22, 44.0, 21.0)])
    func wholePesosUp(cost: Double, margin: Double, price: Double) {
        #expect(PriceSuggestion.price(cost: cost, marginPercent: margin) == price)
    }

    @Test("given an exact result, should not bump it to the next peso (21 / 0.7 is 30.000000000000004)",
          arguments: [(12.0, 40.0, 20.0), (12.0, 50.0, 24.0), (21.0, 30.0, 30.0)])
    func exact(cost: Double, margin: Double, price: Double) {
        #expect(PriceSuggestion.price(cost: cost, marginPercent: margin) == price)
    }

    @Test("given a margin of 100% or more, or no positive cost, should suggest nothing",
          arguments: [(12.0, 100.0), (12.0, 120.0), (0.0, 40.0), (-1.0, 40.0)])
    func none(cost: Double, margin: Double) {
        #expect(PriceSuggestion.price(cost: cost, marginPercent: margin) == nil)
    }
}
