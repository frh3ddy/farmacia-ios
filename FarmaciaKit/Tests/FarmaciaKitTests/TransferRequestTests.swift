import Foundation
import Testing
@testable import FarmaciaKit

/// POST /transfers/batch, POST /transfers/shipments/:id/receive, and the text around them.
struct TransferBatchRequestTests {
    private func json(_ value: some Encodable) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func twoLines(id: String = "r1") -> TransferDraft {
        var draft = TransferDraft(clientRequestId: id)
        draft.set(productId: "asp", name: "Aspirina", available: 12, quantity: 4)
        draft.set(productId: "ibu", name: "Ibuprofeno", available: 3, quantity: 1)
        return draft
    }

    @Test("given two lines, should encode toLocationId, receiveOnSend and items with productId and quantity")
    func encodesBatch() throws {
        let body = try json(twoLines().request(destinationId: "oriente", receiveOnSend: true))
        #expect(body["toLocationId"] as? String == "oriente")
        #expect(body["receiveOnSend"] as? Bool == true)
        #expect(body["clientRequestId"] as? String == "r1")
        let items = try #require(body["items"] as? [[String: Any]])
        #expect(items.map { $0["productId"] as? String } == ["ibu", "asp"])
        #expect(items.map { $0["quantity"] as? Int } == [1, 4])
    }

    @Test("given the same draft encoded twice, should keep the same clientRequestId")
    func retryKeepsId() {
        let draft = twoLines()
        #expect(draft.request(destinationId: "o", receiveOnSend: false).clientRequestId
            == draft.request(destinationId: "o", receiveOnSend: false).clientRequestId)
    }

    @Test("given its request id was used by another store, renewing should keep the list with a new id")
    func renewKeepsLines() {
        var draft = twoLines(id: "r1")
        draft.renewRequestId("r2")
        #expect(draft.clientRequestId == "r2")
        #expect(draft.lines.map(\.productId) == ["ibu", "asp"])
    }

    @Test("after a send succeeds and the draft is reset, should be empty with a new clientRequestId")
    func resetGetsNewId() {
        var draft = twoLines(id: "r1")
        draft.reset(clientRequestId: "r2")
        #expect(draft.lines.isEmpty)
        #expect(draft.clientRequestId == "r2")
    }
}

struct TransferErrorTests {
    @Test("given INSUFFICIENT_STOCK for Aspirina with 4 available, should name the product and what's here")
    func insufficient() {
        #expect(TransferError.message(code: "INSUFFICIENT_STOCK", productName: "Aspirina", available: 4,
                                      destination: "Oriente", fallback: "x") == "Aspirina: solo hay 4 en esta tienda")
    }

    @Test("given INSUFFICIENT_STOCK without the amount, should still name the product")
    func insufficientWithoutAmount() {
        #expect(TransferError.message(code: "INSUFFICIENT_STOCK", productName: "Aspirina", available: nil,
                                      destination: "Oriente", fallback: "x") == "Aspirina: no hay suficientes en esta tienda")
    }

    @Test("given PRODUCT_NOT_SOLD_AT_LOCATION, should say the product isn't sold at the destination")
    func notSold() {
        #expect(TransferError.message(code: "PRODUCT_NOT_SOLD_AT_LOCATION", productName: "Aspirina", available: nil,
                                      destination: "Oriente", fallback: "x") == "Aspirina no se vende en Oriente")
    }

    @Test("given DESTINATION_NOT_CUT_OVER, should say the destination hasn't finished its migration cutover")
    func notCutOver() {
        #expect(TransferError.message(code: "DESTINATION_NOT_CUT_OVER", productName: nil, available: nil,
                                      destination: "Oriente", fallback: "x") == "Oriente aún no ha hecho su corte")
    }

    @Test("given LOCATION_NOT_CUT_OVER, should say this store hasn't finished its migration cutover")
    func originNotCutOver() {
        #expect(TransferError.message(code: "LOCATION_NOT_CUT_OVER", productName: "Aspirina", available: nil,
                                      destination: "Oriente", fallback: "x") == "Esta tienda aún no ha hecho su corte")
    }

    @Test("given RECEIVE_ON_SEND_NOT_ALLOWED, should tell them to send with Confirmar al llegar")
    func receiveOnSendRefused() {
        #expect(TransferError.message(code: "RECEIVE_ON_SEND_NOT_ALLOWED", productName: nil, available: nil,
                                      destination: "Oriente", fallback: "x")
            == "No tienes acceso a Oriente: envía con «Confirmar al llegar»")
    }

    @Test("given CLIENT_REQUEST_ID_REUSED, should ask to send again (the list gets a new id)")
    func requestIdReused() {
        #expect(TransferError.message(code: "CLIENT_REQUEST_ID_REUSED", productName: nil, available: nil,
                                      destination: "Oriente", fallback: "x") == "No se pudo enviar. Toca Enviar de nuevo.")
        #expect(TransferError.needsNewRequestId(code: "CLIENT_REQUEST_ID_REUSED"))
        #expect(!TransferError.needsNewRequestId(code: "INSUFFICIENT_STOCK"))
    }

    @Test("given an unknown or missing code, should show the server's message", arguments: [nil, "SOMETHING_NEW"])
    func unknown(code: String?) {
        #expect(TransferError.message(code: code, productName: "Aspirina", available: nil,
                                      destination: "Oriente", fallback: "Error del servidor") == "Error del servidor")
    }
}

struct ShipmentReceiptTests {
    private func json(_ value: some Encodable) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func overrides(_ receipt: ShipmentReceipt) throws -> [String: Int] {
        let lines = try json(receipt.request)["lines"] as? [[String: Any]] ?? []
        return Dictionary(uniqueKeysWithValues: lines.map { ($0["transferLineId"] as! String, $0["quantityReceived"] as! Int) })
    }

    /// Aspirina went out as two lots (6 + 4); Ibuprofeno as one lot of 5.
    private let shipment = ShipmentReceipt(transfers: [
        .init(id: "asp", lines: [.init(id: "a1", quantity: 6), .init(id: "a2", quantity: 4)]),
        .init(id: "ibu", lines: [.init(id: "i1", quantity: 5)]),
    ])

    @Test("given nothing edited, should send no lines: everything arrives as sent")
    func untouchedSendsNothing() throws {
        #expect(try json(shipment.request).isEmpty)
        #expect(shipment.sent(for: "asp") == 10)
    }

    @Test("given a product edited back to its sent 10, should still send no override")
    func editedBackSendsNothing() throws {
        var receipt = shipment
        receipt.received["asp"] = 10
        #expect(try json(receipt.request).isEmpty)
    }

    @Test("given 8 of 10 Aspirina received, should take the 2 missing from the last lot and read Faltan 2")
    func shortFromLastLot() throws {
        var receipt = shipment
        receipt.received["asp"] = 8
        #expect(try overrides(receipt) == ["a2": 2])
        #expect(receipt.note(for: "asp") == "Faltan 2: se registran como perdidas en el camino.")
        #expect(receipt.note(for: "ibu") == nil)
    }

    @Test("given 3 of 10 received, should empty the last lot and take the rest from the one before")
    func shortAcrossLots() throws {
        var receipt = shipment
        receipt.received["asp"] = 3
        #expect(try overrides(receipt) == ["a1": 3, "a2": 0])
    }

    @Test("given none of 10 received, should send zero for every lot")
    func noneArrived() throws {
        var receipt = shipment
        receipt.received["asp"] = 0
        #expect(try overrides(receipt) == ["a1": 0, "a2": 0])
        #expect(receipt.canReceive)
    }

    @Test("given more received than was sent, or a negative, should be an issue and block Recibir")
    func overReceived() {
        var receipt = shipment
        receipt.received["asp"] = 11
        #expect(receipt.note(for: "asp") == "No puede ser más de 10")
        #expect(!receipt.canReceive)
        receipt.received["asp"] = -1
        #expect(receipt.note(for: "asp") == "La cantidad no puede ser negativa")
        #expect(!receipt.canReceive)
    }
}

struct ReceiveOnSendAccessTests {
    @Test("given a manager without access to Oriente, should not allow receive on send")
    func managerWithoutAccess() {
        #expect(!TransferDraft.receiveOnSendAllowed(isOwner: false, accessibleStoreIds: ["centro"], destinationId: "oriente"))
    }

    @Test("given a manager with access to both stores, should allow it")
    func managerAtBoth() {
        #expect(TransferDraft.receiveOnSendAllowed(isOwner: false, accessibleStoreIds: ["centro", "oriente"], destinationId: "oriente"))
    }

    @Test("given the owner, should allow it")
    func owner() {
        #expect(TransferDraft.receiveOnSendAllowed(isOwner: true, accessibleStoreIds: [], destinationId: "oriente"))
    }
}

struct TransferStatusTests {
    @Test("given each status, should read its Spanish title",
          arguments: [("IN_TRANSIT", "En tránsito"), ("RECEIVED", "Recibida"), ("CANCELLED", "Cancelada"), ("PENDING", "Pendiente")])
    func titles(raw: String, title: String) throws {
        #expect(try #require(TransferStatus(rawValue: raw)).title == title)
        #expect(TransferStatus.title(raw: raw) == title)
    }

    @Test("given a status this app doesn't know yet, should show it as sent instead of failing")
    func unknownStatus() {
        #expect(TransferStatus.title(raw: "PARTIAL") == "PARTIAL")
    }
}

@Suite("En camino: contar lo que llegó")
struct ShipmentCountTests {
    private var receipt: ShipmentReceipt {
        ShipmentReceipt(transfers: [.init(id: "a", lines: [.init(id: "a1", quantity: 6)]), .init(id: "b", lines: [.init(id: "b1", quantity: 1), .init(id: "b2", quantity: 2)]),
                                    .init(id: "c", lines: [.init(id: "c1", quantity: 1)])])
    }

    @Test("given nothing edited, should receive all of it")
    func all() {
        #expect(receipt.missing == 0)
        #expect(receipt.barText == "Llegó todo lo enviado" && receipt.barFigure == "10 de 10")
        #expect(receipt.receiveTitle(store: "Oriente") == "Recibir 10 uds en Oriente")
        #expect(receipt.doneText(store: "Oriente") == "10 uds ya están en el inventario de Oriente.")
    }

    @Test("given units missing, should say how many and that they're recorded as lost")
    func short() {
        var receipt = receipt
        receipt.received = ["a": 4, "b": 0]
        #expect(receipt.missing == 5)
        #expect(receipt.barText == "Faltan 5 uds en 2 productos" && receipt.barFigure == "5 de 10")
        #expect(receipt.confirmTitle == "¿Faltan 5 unidades?")
        #expect(receipt.note(for: "b") == "No llegó ninguna: las 3 se registran como perdidas en el camino.")
        #expect(receipt.doneText(store: "Oriente") == "5 uds ya están en el inventario de Oriente. 5 uds quedaron como perdidas en el camino.")
    }

    @Test("given one missing, should use the singular")
    func one() {
        var receipt = receipt
        receipt.received = ["c": 0]
        #expect(receipt.barText == "Falta 1 ud en 1 producto" && receipt.confirmTitle == "¿Falta 1 unidad?")
        #expect(receipt.note(for: "c") == "No llegó: se registra como perdida en el camino.")
        receipt.received = ["a": 5]
        #expect(receipt.note(for: "a") == "Falta 1: se registra como perdida en el camino.")
    }

    @Test("given nothing arrived, should say so on the button")
    func none() {
        var receipt = receipt
        receipt.received = ["a": 0, "b": 0, "c": 0]
        #expect(receipt.receiveTitle(store: "Oriente") == "Registrar que no llegó nada")
        #expect(receipt.doneText(store: "Oriente") == "10 uds quedaron como perdidas en el camino.")
    }

    @Test("should show each lot's month and number, and warn within 60 days")
    func lots() throws {
        let now = try #require(LocalDay.date(from: "2026-12-24"))
        func day(_ text: String) throws -> Date { try Date(text + "T18:00:00Z", strategy: .iso8601) }
        let far = ShippedLot(quantity: 6, expiry: try day("2027-06-30"), lotNumber: "TP4412"), near = ShippedLot(quantity: 1, expiry: try day("2027-01-11"), lotNumber: nil)
        #expect(ShippedLot.text([far], now: now) == "vence en junio · lote TP4412")
        #expect(ShippedLot.text([near, far], now: now) == "1 · vence en enero\n6 · vence en junio · lote TP4412")
        #expect(ShippedLot.text([ShippedLot(quantity: 2, expiry: nil, lotNumber: nil)]) == "sin caducidad registrada")
        let arrivedLate = try #require(LocalDay.date(from: "2027-01-12"))
        #expect(ShippedLot.text([near], now: arrivedLate) == "venció este mes · por retirar")
    }
}

/// What the receiving screen says about the lots that arrive.
struct ShipmentExpiryTests {
    private let now = ISO8601DateFormatter().date(from: "2027-01-02T18:00:00Z")!
    private func lot(_ quantity: Int, _ day: String?) -> ShippedLot {
        ShippedLot(quantity: quantity, expiry: day.map { ISO8601DateFormatter().date(from: "\($0)T18:00:00Z")! }, lotNumber: nil)
    }

    @Test("given a lot that expired on the way, should say to keep it off the shelf, never to put it at the front")
    func expired() {
        #expect(ShipmentExpiry.warnings([("Dialgin", [lot(2, "2027-01-01")])], now: now)
            == [.init(text: "1 llega vencido: Dialgin (2 uds). Recíbelo, no lo pongas a la venta y regístralo como merma.", tone: .critical)])
        #expect(ShipmentExpiry.warnings([("Dialgin", [lot(2, "2027-01-01"), lot(1, "2026-12-01")]), ("Agin", [lot(1, "2027-01-01")])], now: now)
            == [.init(text: "2 llegan vencidos: Dialgin (3 uds) · Agin (1 ud). Recíbelos, no los pongas a la venta y regístralos como merma.", tone: .critical)])
    }

    @Test("given lots expiring within 60 days, should say to put them at the front")
    func soon() {
        #expect(ShipmentExpiry.warnings([("Dialgin", [lot(2, "2027-02-01"), lot(5, "2028-02-01")])], now: now)
            == [.init(text: "1 llega por vencer: Dialgin (vence en febrero). Acomódalo al frente para que se venda primero.", tone: .caution)])
        #expect(ShipmentExpiry.warnings([("Dialgin", [lot(2, "2027-02-01")]), ("Agin", [lot(1, "2027-03-01")])], now: now)
            == [.init(text: "2 llegan por vencer: Dialgin (vence en febrero) · Agin (vence en marzo). Acomódalos al frente para que se vendan primero.", tone: .caution)])
    }

    @Test("given an expired and a good lot of one product, should warn about each, the expired one first")
    func both() {
        let warnings = ShipmentExpiry.warnings([("Dialgin", [lot(2, "2027-01-01"), lot(4, "2027-02-01")])], now: now)
        #expect(warnings.map(\.tone) == [.critical, .caution])
        #expect(warnings.last?.text.contains("Dialgin (vence en febrero)") == true)
    }

    @Test("given far or undated lots, should say nothing")
    func nothing() { #expect(ShipmentExpiry.warnings([("Dialgin", [lot(2, "2027-09-01"), lot(1, nil)])], now: now).isEmpty) }

    @Test("a product's lots should read in the tone of the worst one", arguments: [("2027-01-01", Tone.critical), ("2027-02-01", .caution), ("2027-09-01", .neutral)])
    func tone(day: String, expected: Tone) {
        #expect(ShippedLot.tone([lot(1, "2028-05-01"), lot(1, day), lot(1, nil)], now: now) == expected)
    }
}
