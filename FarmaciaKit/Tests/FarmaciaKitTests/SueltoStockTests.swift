import Foundation
import Testing
@testable import FarmaciaKit

@Suite("A suelto with boxes behind it")
struct SueltoStockTests {
    private let quiet = StockAlert(level: .none, priority: 0, paused: false, pauseReason: nil)

    @Test("given 0 pieces and boxes to open, should say so quietly instead of Agotado",
          arguments: [(3, "Sin piezas · 3 cajas"), (1, "Sin piezas · 1 caja")])
    func boxesBehind(boxes: Int, text: String) {
        let level = StockLevel(quantity: 0, alert: quiet, boxes: boxes)
        #expect(level == .boxes(boxes))
        #expect(level.label == text && level.detailText == text && level.boxesText == text)
        #expect(level.tone == .neutral)
    }

    @Test("given no box to open, or a product that isn't a suelto, should stay Agotado", arguments: [0, nil])
    func noBoxes(boxes: Int?) {
        let level = StockLevel(quantity: 0, alert: quiet, boxes: boxes)
        #expect(level == .empty && level.boxesText == nil)
    }

    @Test("given pieces on hand, should ignore the boxes")
    func pieces() {
        #expect(StockLevel(quantity: 2, alert: quiet, boxes: 3) == .ok)
    }

    @Test("given a paused suelto, should stay paused")
    func paused() {
        let alert = StockAlert(level: .none, priority: 0, paused: true, pauseReason: nil)
        #expect(StockLevel(quantity: 0, alert: alert, boxes: 3) == .paused(nil))
    }

    @Test("given 0 pieces with boxes, should count as in stock, like the server's chips")
    func tally() {
        #expect(StockTally([(0, quiet, 3), (0, quiet, 0), (5, quiet, nil)]) == StockTally(outOfStock: 1, inStock: 2, paused: 0))
    }

    @Test("given 0 pieces, should be in Sin existencia only without boxes", arguments: [(3, false), (0, true)])
    func rowState(boxes: Int, isOut: Bool) {
        let build = ProductRowFactsBuilder.build(.init(stock: 0, price: 10, cost: nil, alert: quiet, lots: [], now: Date(), boxes: boxes))
        #expect(build.active.contains(.sinExistencia) == isOut)
    }

    @Test("given a cache saved before the boxes, should clear")
    func cache() {
        #expect(ProductCacheScope(locationId: "centro").needsClear(storedKey: "store:centro|gtin|codes"))
    }

    @Test("given another store at 0 with boxes, should say so there too; without the field, as before")
    func otherStore() throws {
        let json = Data(#"{"data":[{"locationId":"o","locationName":"Oriente","quantity":0,"boxesAvailable":5},{"locationId":"l","locationName":"Lolita","quantity":0}]}"#.utf8)
        let stores = try JSONDecoder().decode(StoreStockResponse.self, from: json).data
        #expect(stores.map(\.boxesText) == ["Sin piezas · 5 cajas", nil])
        #expect(StoreStock.rows(stores, currentLocationId: "l").map(\.boxesText) == [nil, "Sin piezas · 5 cajas"])
    }
}
