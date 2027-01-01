import Foundation
import Testing
@testable import FarmaciaKit

/// Every store's stock of one product (GET /products/:id/stock), for the
/// product detail and the receiving form.
struct StoreStockTests {
    let centro = StoreStock(locationId: "c", locationName: "Centro", quantity: 0)
    let norte = StoreStock(locationId: "n", locationName: "Norte", quantity: 7)
    let sur = StoreStock(locationId: "s", locationName: "Sur", quantity: 0)

    @Test("given the API response, should decode each store's quantity in order")
    func decodes() throws {
        let json = Data(#"{"success":true,"data":[{"locationId":"c","locationName":"Centro","quantity":0},{"locationId":"n","locationName":"Norte","quantity":7}]}"#.utf8)
        let response = try JSONDecoder().decode(StoreStockResponse.self, from: json)
        #expect(response.data == [centro, norte])
    }

    @Test("given the list, product detail should show the other stores, not this one")
    func otherStores() {
        #expect(StoreStock.others([centro, norte, sur], currentLocationId: "c") == [norte, sur])
    }

    @Test("given a product sold only here, or one that doesn't track stock, there are no other stores to show")
    func nothingElsewhere() {
        #expect(StoreStock.others([centro], currentLocationId: "c").isEmpty)
        #expect(StoreStock.others([], currentLocationId: "c").isEmpty)
    }

    @Test("given this store is at 0, a store that has it should stand out; one at 0 should not")
    func standsOutWhenOutHere() {
        #expect(norte.standsOut(hereQuantity: 0))
        #expect(!sur.standsOut(hereQuantity: 0))
    }

    @Test("given this store has stock, no store should stand out")
    func nothingStandsOutWhenInStockHere() {
        #expect(!norte.standsOut(hereQuantity: 3))
    }

    @Test("given the list, receiving's card should list this store first, then the others in order")
    func receivingRows() {
        let rows = StoreStock.rows([centro, norte, sur], currentLocationId: "n")
        #expect(rows.map(\.id) == ["n", "c", "s"])
        #expect(rows.map(\.name) == ["Norte", "Centro", "Sur"])
        #expect(rows.map(\.quantity) == [7, 0, 0])
        #expect(rows.map(\.isCurrent) == [true, false, false])
    }

    @Test("given an empty list (stock not tracked) or a failed fetch, receiving should show no rows")
    func noRows() {
        #expect(StoreStock.rows([], currentLocationId: "c").isEmpty)
    }

    @Test("given this store missing from the list, every row is another store")
    func noCurrentRow() {
        #expect(StoreStock.rows([centro, sur], currentLocationId: "n").map(\.isCurrent) == [false, false])
    }

    @Test("given the list, receiving's stock preview should start from this store's fresh quantity")
    func hereQuantity() {
        #expect(StoreStock.here([centro, norte, sur], currentLocationId: "n") == 7)
    }

    @Test("given this store missing from the list (failed fetch, not tracked), should be nil")
    func hereMissing() {
        #expect(StoreStock.here([], currentLocationId: "n") == nil)
        #expect(StoreStock.here([centro], currentLocationId: nil) == nil)
    }

    @Test("given a product that tracks stock and is sold at every store, should fetch (and show a skeleton while loading)")
    func fetchesWhenOtherStoresMayHaveIt() {
        #expect(StoreStock.isExpected(tracksInventory: true, soldOnlyAtLocationId: nil))
        #expect(StoreStock.isExpected(tracksInventory: nil, soldOnlyAtLocationId: nil))
    }

    @Test("given a product that doesn't track stock, or is sold at one store only, there's nothing elsewhere to load")
    func skipsWhenNothingElsewhere() {
        #expect(!StoreStock.isExpected(tracksInventory: false, soldOnlyAtLocationId: nil))
        #expect(!StoreStock.isExpected(tracksInventory: true, soldOnlyAtLocationId: "c"))
    }

    @Test("given the stores this employee knows, the loading card should have one row per other store", arguments: [(2, 1), (3, 2)])
    func placeholderRows(known: Int, rows: Int) {
        #expect(StoreStock.placeholderRows(knownLocations: known) == rows)
    }

    @Test("given an employee assigned to one store (or none known), the loading card should still have one row")
    func atLeastOnePlaceholderRow() {
        #expect(StoreStock.placeholderRows(knownLocations: 1) == 1)
        #expect(StoreStock.placeholderRows(knownLocations: 0) == 1)
    }

    @Test("given units being received, this store's row should read 26 → 31 uds, the others unchanged")
    func rowShowsTheArrow() {
        let rows = StoreStock.rows([StoreStock(locationId: "o", locationName: "Oriente", quantity: 26),
                                    StoreStock(locationId: "c", locationName: "Centro", quantity: 7)],
                                   currentLocationId: "o")
        #expect(rows[0].unitsText(adding: 5) == "26 → 31 uds")
        #expect(rows[0].unitsText(adding: nil) == "26 uds")
        let none = StoreStock.rows([StoreStock(locationId: "o", locationName: "Oriente", quantity: 0)], currentLocationId: "o")
        #expect(none[0].unitsText(adding: 1) == "0 → 1 ud")
        #expect(rows[0].unitsText(adding: 0) == "26 uds")
        #expect(rows[1].unitsText(adding: 5) == "7 uds")
    }

    @Test("given the store that receives a transfer, should say its stock, that it's loading, or that it's unknown, never 0")
    func receivingText() {
        let stores = [StoreStock(locationId: "lol", locationName: "Lolita", quantity: 3),
                      StoreStock(locationId: "ori", locationName: "Oriente", quantity: 0)]
        #expect(StoreStock.receivingText(stores, locationId: "lol") == "3 uds")
        #expect(StoreStock.receivingText(stores, locationId: "ori") == "0 uds")
        #expect(StoreStock.receivingText(nil, locationId: "ori") == "Cargando…")
        #expect(StoreStock.receivingText([], locationId: "ori") == "Sin dato")
    }
}
