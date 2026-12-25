import Foundation
import Testing
@testable import FarmaciaKit

/// Board Valuación: GET /inventory/reports/valuation as the screen shows it.
struct StockValueTests {
    // 25 Dec 2026, 12:00 in Mexico City.
    let now = Date(timeIntervalSince1970: 1_798_221_600)
    let mexico = TimeZone(identifier: "America/Mexico_City")!

    private func lot(_ id: String, _ quantity: Int, _ value: String, age: Int = 0, expires: Int? = nil) -> BatchValuation {
        BatchValuation(batchId: id, quantity: quantity, value: value, receivedAt: now, age: age,
                       expiryDate: expires.map { now.addingTimeInterval(Double($0) * 86_400) })
    }

    private func product(_ id: String, _ quantity: Int, _ value: String, _ lots: [BatchValuation] = []) -> ProductValuation {
        ProductValuation(productId: id, productName: id, sku: nil, totalQuantity: quantity, totalValue: value, averageCost: "0", batches: lots)
    }

    private func value(units: Int = 10, total: String = "100", transit: String? = nil, products: [ProductValuation] = [],
                       ages: [String] = ["0", "0", "0", "0"]) -> StockValue {
        let buckets = ages.map { AgingBucket(units: 0, value: $0) }
        let report = ValuationReport(
            asOfDate: now, locationId: nil,
            summary: ValuationSummary(totalUnits: units, totalValue: total, totalProducts: products.count,
                                      averageCostPerUnit: "0", inTransitValue: transit),
            byProduct: products,
            agingSummary: AgingSummary(under30Days: buckets[0], days30to60: buckets[1], days60to90: buckets[2], over90Days: buckets[3]))
        return StockValue(report, now: now, timeZone: mexico)
    }

    @Test func decodesTheReportWithStockInTransit() throws {
        let json = #"""
        {"asOfDate":"2026-12-25T18:00:00Z",
         "summary":{"totalUnits":3,"totalValue":"30.5","totalProducts":1,"averageCostPerUnit":"10.17","inTransitValue":"4.25"},
         "byProduct":[{"productId":"p","productName":"Losartán","sku":null,"totalQuantity":3,"totalValue":"30.5","averageCost":"10.17","batches":[]}],
         "agingSummary":{"under30Days":{"units":3,"value":"30.5"},"days30to60":{"units":0,"value":"0"},
                         "days60to90":{"units":0,"value":"0"},"over90Days":{"units":0,"value":"0"}}}
        """#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let stock = StockValue(try decoder.decode(ValuationReport.self, from: Data(json.utf8)), now: now, timeZone: mexico)
        #expect(stock.onHand == Decimal(string: "30.5"))
        #expect(stock.total == Decimal(string: "34.75"))
    }

    @Test func oneStoreHasNothingInTransit() {
        let stock = value(total: "100")
        #expect(stock.inTransit == nil)
        #expect(stock.total == 100)
    }

    // The average covers what is on the shelves, not what is on its way.
    @Test func subtitleAveragesTheShelvesOnly() {
        #expect(value(units: 9846, total: "412380", transit: "3410").subtitle == "9,846 piezas en estante · costo promedio $41.88")
        #expect(value(units: 1, total: "5").subtitle == "1 pieza en estante · costo promedio $5.00")
        #expect(value(units: 0, total: "0").subtitle == "0 piezas en estante")
    }

    @Test func expiryCountsProductsOnceAndAddsTheirLots() {
        let stock = value(products: [
            product("a", 9, "90", [lot("1", 3, "30", expires: 0), lot("2", 2, "20", expires: -40), lot("3", 4, "40", expires: 90)]),
            product("b", 2, "20", [lot("4", 1, "7.5", expires: 1), lot("5", 1, "12.5", expires: 91)]),
            product("c", 1, "10", [lot("6", 1, "10")]),
        ])
        // Expired from the start of its expiry day, as everywhere in the app.
        #expect(stock.expired == .init(value: 50, products: 1))
        #expect(stock.soon == .init(value: Decimal(string: "47.5")!, products: 2))
    }

    @Test func lotsWithNothingLeftDontCountAsExpired() {
        let stock = value(products: [product("a", 1, "10", [lot("1", 0, "0", expires: -5), lot("2", 1, "10")])])
        #expect(stock.expired == .init(value: 0, products: 0))
    }

    @Test func agesShareTheShelvesValue() {
        let ages = value(total: "412380", ages: ["148210", "96540", "61870", "105760"]).ages
        #expect(ages.map(\.label) == ["Menos de 30 días", "30 a 60 días", "60 a 90 días", "Más de 90 días"])
        #expect(ages.map(\.percent) == ["36%", "23%", "15%", "26%"])
    }

    @Test func agesWithoutValueHaveNoShare() {
        let ages = value(total: "0").ages
        #expect(ages.map(\.percent) == ["0%", "0%", "0%", "0%"])
        #expect(ages.map(\.share) == [0, 0, 0, 0])
    }

    @Test func topProductsAreTheFiveWorthMostAndTheRestIsAddedUp() {
        let products = (1...7).map { product("p\($0)", $0, "\($0 * 10)", [lot("x\($0)", 1, "0", age: 5), lot("y\($0)", 1, "0", age: 40)]) }
        let stock = value(total: "280", products: products)
        #expect(stock.top.map(\.name) == ["p7", "p6", "p5", "p4", "p3"])
        #expect(stock.top.first?.subtitle == "7 pzas · lote más antiguo: 40 días")
        #expect(stock.rest == .init(value: 30, products: 2))
    }

    @Test func productLinesReadWellInSingular() {
        let stock = value(products: [product("a", 1, "10", [lot("1", 1, "10", age: 1)]), product("b", 2, "5")])
        #expect(stock.top.map(\.subtitle) == ["1 pza · lote más antiguo: 1 día", "2 pzas"])
        #expect(stock.rest == nil)
    }

    // The business covers every store; the split lists only the ones this person is assigned to.
    @Test func splitNamesWhatTheListedStoresLeaveOut() {
        let business = value(total: "100", transit: "5")
        #expect(business.otherStores(besides: [60, 30]) == 10)
        #expect(business.otherStores(besides: [60, 40]) == nil)
        #expect(business.otherStores(besides: [60, nil]) == nil) // one didn't load: the gap may be its own
        #expect(business.otherStores(besides: [60, 41]) == nil) // sold between one answer and the next
    }
}
