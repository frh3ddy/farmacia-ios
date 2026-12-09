import Foundation
import Testing
@testable import FarmaciaKit

/// Nuevo producto board (docs/design/boards/NewProduct.dc.html): the bottom bar's "Falta" line, the Margen line,
/// the availability subtitles and the initial lot's value.
struct NewProductBoardTests {
    @Test("given a fresh form, should say the name and price are missing, in form order")
    func missingFresh() {
        #expect(ProductDraft().missingLine == "Falta: nombre · precio")
    }

    @Test("given a stock without cost, a zero price and a bad code, should list costo, precio and código de barras")
    func missingCostAndPrice() {
        var draft = ProductDraft()
        draft.name = "Paracetamol"
        draft.initialStock = 3
        draft.sellingPrice = 0
        draft.gtin = "12"
        #expect(draft.missingLine == "Falta: costo · precio · código de barras")
    }

    @Test("given everything needed, should have no Falta line")
    func missingNone() {
        var draft = ProductDraft()
        draft.name = "Paracetamol"
        draft.sellingPrice = 20
        #expect(draft.missingLine == nil)
    }

    @Test("given a price and a cost, should read the percent and the pesos per unit")
    func marginLine() throws {
        let margin = try #require(PriceMargin(price: 20, cost: 12))
        #expect(margin.line == "40% · $8.00 por unidad")
    }

    @Test("given a cost above the price, should show the loss with a minus sign")
    func marginLoss() throws {
        let margin = try #require(PriceMargin(price: 10, cost: 12))
        #expect(margin.line == "-20% · -$2.00 por unidad")
    }

    @Test("given sold at all stores, should name them; else only the session's")
    func locationNote() {
        var draft = ProductDraft()
        #expect(draft.locationNote(stores: ["Oriente", "Farmacia Lolita"], current: "Oriente") == "Oriente y Farmacia Lolita")
        #expect(draft.locationNote(stores: ["A", "B", "C"], current: "A") == "A, B y C")
        draft.soldAtAllLocations = false
        #expect(draft.locationNote(stores: ["Oriente", "Farmacia Lolita"], current: "Oriente") == "Solo en Oriente")
    }

    @Test("given the Square switch, should say what it creates or that it stays out of the POS")
    func syncNote() {
        var draft = ProductDraft()
        #expect(draft.syncNote == "Crea el artículo con precio, SKU, código e inventario")
        draft.syncToSquare = false
        #expect(draft.syncNote == "Solo en Inventario · no aparece en el POS")
    }

    @Test("given a quantity, should value the lot at cost, or say the cost is missing")
    func lotValue() {
        var draft = ProductDraft()
        draft.initialStock = 12
        #expect(draft.lotValue == "falta costo")
        draft.costPrice = 17.9
        #expect(draft.lotValue == "$214.80")
    }
}

/// The board's Margen colors: red only for a loss, amber below 25%, ink otherwise.
struct NewProductMarginToneTests {
    @Test("given a margin, should tone it as the board", arguments: [
        (20.0, 12.0, Tone.neutral), (20.0, 16.0, .caution), (20.0, 15.0, .neutral), (10.0, 12.0, .critical), (10.0, 10.0, .caution),
    ])
    func tone(price: Double, cost: Double, expected: Tone) throws {
        let margin = try #require(PriceMargin(price: price, cost: cost))
        #expect(margin.boardTone == expected)
    }
}
