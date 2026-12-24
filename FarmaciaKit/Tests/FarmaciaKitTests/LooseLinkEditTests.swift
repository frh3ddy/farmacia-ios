import Testing
@testable import FarmaciaKit

/// Board `Sueltos`: one box's link, new or being edited.
@Suite("Sueltos: vincular y editar")
struct LooseLinkEditTests {
    /// A new link: Paracetamol, 20 pieces.
    private func draft(boxQuantity: Int? = 20, suelto: String? = "suelto", original: String? = nil,
                       text: String = "20", links: [String: String] = [:]) -> LooseLinkEdit {
        LooseLinkEdit(boxId: "box", boxQuantity: boxQuantity, sueltoId: suelto, originalSueltoId: original,
                      quantityText: text, links: links)
    }

    @Test("A new link can be saved once it has box, suelto and pieces")
    func newLink() {
        #expect(draft().request == LooseLinkRequest(looseProductId: "suelto", quantity: nil))
        #expect(draft(suelto: nil).request == nil)
        #expect(draft(boxQuantity: nil, text: "").request == nil)
        #expect(draft(boxQuantity: nil, text: "12").request == LooseLinkRequest(looseProductId: "suelto", quantity: 12))
    }

    @Test("Clearing the pieces isn't the same as leaving them", arguments: ["", " ", "0", "1.5", "-2"])
    func badPieces(text: String) {
        #expect(draft(text: text).request == nil)
    }

    @Test("Editing saves only when something changed")
    func editing() {
        #expect(draft(original: "suelto").request == nil)
        #expect(draft(original: "otro").request == LooseLinkRequest(looseProductId: "suelto", quantity: nil))
        #expect(draft(original: "suelto", text: "10").request == LooseLinkRequest(looseProductId: "suelto", quantity: 10))
    }

    @Test("A suelto that opens back into the box, directly or through others, is a circle")
    func loop() {
        #expect(draft(links: ["suelto": "box"]).isLoop)
        #expect(draft(links: ["suelto": "media", "media": "box"]).isLoop)
        #expect(draft(links: ["suelto": "box"]).request == nil)
        #expect(!draft(links: ["suelto": "otro"]).isLoop)
        // A circle that doesn't touch the box still ends.
        #expect(!draft(links: ["suelto": "a", "a": "suelto"]).isLoop)
        #expect(draft(suelto: "box").isLoop)
        #expect(!draft(suelto: nil).isLoop)
    }

    @Test("Changing the pieces warns that it applies in every store; a first number doesn't change anything")
    func piecesNote() {
        #expect(draft(text: "10").piecesNote == "Cambia de 20 a 10 en todas las sucursales. Desde ahora, cada caja que se abra, a mano o por una venta, da 10 piezas.")
        #expect(draft(text: "1").piecesNote?.hasSuffix("da 1 pieza.") == true)
        #expect(draft().piecesNote == nil)
        #expect(draft(boxQuantity: nil, text: "12").piecesNote == nil)
        #expect(draft(boxQuantity: nil, text: "").piecesNote == "Esta caja no tiene piezas por caja. Escríbelas: sin ellas no se puede abrir, ni a mano ni por una venta.")
    }

    @Test func title() {
        #expect(draft().title(store: "Lolita") == "Vincular en Lolita")
        #expect(draft(original: "suelto").title(store: "Lolita") == "Guardar")
        #expect(draft(original: "suelto", text: "10").title(store: "Lolita") == "Guardar · 10 piezas en todas las sucursales")
        #expect(draft(original: "suelto", text: "1").title(store: "Lolita") == "Guardar · 1 pieza en todas las sucursales")
    }

    @Test("A row says the pieces and what's there")
    func rowText() {
        #expect(LooseLinkForm.rowText(quantity: 10, boxes: 2, loose: 4) == "10 piezas por caja · hay 2 cajas y 4 sueltas")
        #expect(LooseLinkForm.rowText(quantity: 1, boxes: 1, loose: 1) == "1 pieza por caja · hay 1 caja y 1 suelta")
        #expect(LooseLinkForm.rowText(quantity: nil, boxes: 0, loose: 0) == "Faltan las piezas por caja · hay 0 cajas y 0 sueltas")
    }

    @Test("The search finds the box or the suelto, by any words, without accents")
    func matches() {
        let names = ["Aspirina Protec 100 mg ácido acetilsalicílico", "Aspirina tab"]
        #expect(LooseLinkForm.matches("", names: names))
        #expect(LooseLinkForm.matches("ACIDO protec", names: names))
        #expect(LooseLinkForm.matches(" tab ", names: names))
        #expect(!LooseLinkForm.matches("advil", names: names))
    }
}
