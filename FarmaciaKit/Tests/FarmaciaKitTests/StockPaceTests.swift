import Testing
@testable import FarmaciaKit

struct StockPaceTests {
    @Test func inStockReadsPerDayAndCover() {
        #expect(StockPace.text(stock: 24, perDay: 2) == "~2/día · cubre 12 d")
        #expect(StockPace.text(stock: 10, perDay: 1) == "~1/día · cubre 10 d")
    }

    @Test func outOfStockSaysItSoldThatMuch() {
        #expect(StockPace.text(stock: 0, perDay: 3) == "vendía ~3/día")
    }

    @Test func slowSellersKeepOneDecimalInsteadOfZero() {
        #expect(StockPace.text(stock: 6, perDay: 0.4) == "~0.4/día · cubre 15 d")
    }

    @Test func noRateOrNoSalesMeansNoLine() {
        #expect(StockPace.text(stock: 5, perDay: nil) == nil)
        #expect(StockPace.text(stock: 5, perDay: 0) == nil)
    }
}
