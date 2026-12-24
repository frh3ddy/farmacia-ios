import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Traspasar: search and result states")
struct TransferStatesTests {
    private func draft() -> TransferDraft {
        var draft = TransferDraft()
        draft.set(productId: "a", name: "A", available: 11, quantity: 2)
        draft.set(productId: "c", name: "C", available: 5, quantity: 1)
        return draft
    }

    @Test("should say what each result can do: listed, add, or nothing without stock")
    func results() {
        #expect(draft().searchAction(productId: "a", available: 11) == "En la lista · 2")
        #expect(draft().searchAction(productId: "b", available: 5) == "+ Agregar")
        #expect(draft().searchAction(productId: "b", available: 0) == nil)
        #expect(draft().searchAction(productId: "b", available: nil) == nil)
        #expect(TransferDraft.pickerSubtitle(sku: "750", available: 0) == "SKU 750 · sin existencias aquí")
        #expect(TransferDraft.pickerSubtitle(sku: nil, available: 0) == "Sin existencias aquí")
    }

    @Test("should count under the results those that can't be sent")
    func note() {
        #expect(TransferDraft.searchNote(stock: [11, 5]) == "Toca uno para elegir cuántas.")
        #expect(TransferDraft.searchNote(stock: [11, 0]) == "1 sin existencias aquí: no se puede enviar. Toca uno para elegir cuántas.")
        #expect(TransferDraft.searchNote(stock: [0, nil]) == "2 sin existencias aquí: no se pueden enviar.")
    }

    @Test("given a send, should keep only what the server's shipment doesn't have, as a new one")
    func sent() {
        var list = draft()
        list.markMayHaveSent()
        let id = list.clientRequestId
        list.markSent(["a"])
        #expect(list.lines.map(\.productId) == ["c"] && list.clientRequestId != id)
        #expect(list.sendWarning == nil)
        list.setQuantity(2, for: "c")
        #expect(list.sendWarning == nil)
    }

    @Test("should tell a send that landed from one on its way, and what stayed")
    func result() {
        let landed = TransferSent(destination: "Farmacia Lolita", inTransit: false, products: 3, pieces: 12, left: 1, leftExpired: 1)
        #expect(landed.title == "Enviado a Farmacia Lolita")
        #expect(landed.detail == "3 productos · 12 unidades. Ya están en su inventario. Lo que tenía vencidas sigue en la lista.")
        let onItsWay = TransferSent(destination: "Oriente", inTransit: true, products: 1, pieces: 1, left: 0, leftExpired: 0)
        // A retry answers with the first shipment: a product added after it didn't go.
        let replayed = TransferSent(destination: "Oriente", inTransit: false, products: 2, pieces: 2, left: 2, leftExpired: 1)
        #expect(replayed.detail.hasSuffix(" Lo que no se envió sigue en la lista."))
        #expect(onItsWay.title == "En camino a Oriente")
        #expect(onItsWay.detail == "1 producto · 1 unidad. Oriente lo confirmará al recibir.")
    }

    @Test("given only products that can't go, should have nothing to send")
    func nothing() {
        #expect(TransferDraft().sendTitle(store: "Lolita") == "Enviar")
        #expect(draft().sendTitle(store: "Lolita", without: ["a", "c"]) == "Nada que enviar")
        #expect(draft().sendTitle(store: "Lolita", without: ["c"]) == "Enviar 2 uds a Lolita")
    }
}
