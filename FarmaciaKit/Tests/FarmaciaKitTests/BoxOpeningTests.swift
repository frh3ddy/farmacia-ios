import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Abrir caja")
struct BoxOpeningTests {
    private let now = Date(timeIntervalSince1970: 1_798_135_200) // 2026-12-24 12:00 in Mexico City

    private func lot(_ quantity: Int, received day: Double, expires: Int?) -> BatchValuation {
        BatchValuation(batchId: "\(day)", quantity: quantity, receivedAt: Date(timeIntervalSince1970: day * 86_400),
                       expiryDate: expires.map { now.addingTimeInterval(Double($0) * 86_400) })
    }
    private func opening(_ lots: [BatchValuation], loose: Int = 12) -> BoxOpening {
        BoxOpening(boxId: "b", pieces: 20, looseNow: loose, lots: lots, now: now)
    }

    @Test("given 3 boxes, should show what opening 2 changes and never pass the stock")
    func change() {
        var o = opening([lot(2, received: 2, expires: 260), lot(1, received: 1, expires: 108)])
        #expect(o.count == 1 && o.maximum == 3)
        o.setCount(2)
        #expect(o.boxChange == "3 → 1" && o.looseChange == "12 → 52")
        #expect(o.title == "Abrir 2 cajas · +40 piezas")
        o.setCount(9)
        #expect(o.count == 3)
        o.setCount(0)
        #expect(o.count == 1 && o.title == "Abrir 1 caja · +20 piezas")
    }

    @Test("should take the oldest received first, and the pieces the soonest date among the boxes taken")
    func expiry() {
        var o = opening([lot(1, received: 1, expires: 300), lot(1, received: 2, expires: 40), lot(1, received: 3, expires: nil)])
        #expect(o.note == .init(text: "Las piezas vencen en octubre de 2027, como la caja más próxima a vencer de las que abres.", tone: .neutral))
        o.setCount(2)
        #expect(o.note == .init(text: "Las piezas vencen en febrero: véndelas primero.", tone: .caution))
        #expect(opening([lot(1, received: 1, expires: nil)]).note?.text == "Esta caja no tiene caducidad registrada: las piezas tampoco.")
    }

    @Test("given an expired first box, should not open and say how many to write off")
    func expired() {
        let o = opening([lot(1, received: 1, expires: -12), lot(1, received: 2, expires: 300), lot(2, received: 3, expires: -1)])
        #expect(o.isBlocked && !o.canOpen && o.expiredBoxes == 3)
        #expect(!opening([lot(1, received: 1, expires: 300), lot(1, received: 2, expires: -5)]).isBlocked)
        #expect(!opening([]).canOpen)
    }

    @Test("given an answer that never came, should keep the same opening for the repeat")
    func repeatSafe() {
        var o = opening([lot(3, received: 1, expires: nil)])
        let first = o.request.clientRequestId
        o.setCount(2)
        #expect(o.request == BreakBulkRequest(boxProductId: "b", boxQuantity: 2, clientRequestId: first))
        o.markMayHaveOpened(sentAt: now)
        o.setCount(3)
        #expect(o.count == 2 && o.mayHaveOpened && o.request.clientRequestId == first)
    }

    @Test("given no answer, should only allow the repeat after someone says it didn't open, and as the same opening")
    func confirmed() {
        var o = opening([lot(3, received: 1, expires: nil)])
        o.setCount(2)
        let request = o.request
        o.markMayHaveOpened(sentAt: now)
        #expect(o.needsAnswer && !o.canOpen)
        o.confirmNotOpened()
        #expect(!o.needsAnswer && o.canOpen)
        o.setCount(1)
        #expect(o.request == request)
        o.markMayHaveOpened(sentAt: now)
        #expect(o.needsAnswer)
    }

    @Test("given the screen opened again, should bring back the opening without an answer, per store and box")
    func pending() throws {
        let defaults = try #require(UserDefaults(suiteName: "BoxOpeningTests"))
        defer { defaults.removePersistentDomain(forName: "BoxOpeningTests") }
        var sent = opening([lot(3, received: 1, expires: nil)])
        sent.setCount(2)
        PendingBoxOpening(request: sent.request, sentAt: now).save(to: defaults, locationId: "A")
        #expect(PendingBoxOpening.boxes(defaults, locationId: "A", among: ["b", "c"]) == ["b"])
        #expect(PendingBoxOpening.boxes(defaults, locationId: "B", among: ["b", "c"]).isEmpty)
        #expect(PendingBoxOpening.load(defaults, locationId: "B", boxId: "b") == nil)
        #expect(PendingBoxOpening.load(defaults, locationId: "A", boxId: "other") == nil)

        let saved = try #require(PendingBoxOpening.load(defaults, locationId: "A", boxId: "b"))
        var again = BoxOpening(boxId: "b", pieces: 20, looseNow: 12, lots: [lot(3, received: 1, expires: nil)], now: now, pending: saved)
        #expect(again.needsAnswer && again.request == sent.request && again.sentAt == now)
        #expect(again.questionText == "El \(DisplayDate.timestamp(now)) se mandaron abrir 2 cajas y no hubo respuesta: puede que ya se hayan abierto. Revisa Movimientos antes de seguir.")
        // It did open, so fewer are left: never more than the stock.
        again = BoxOpening(boxId: "b", pieces: 20, looseNow: 52, lots: [lot(1, received: 1, expires: nil)], now: now, pending: saved)
        again.confirmNotOpened()
        #expect(again.count == 1 && again.request.clientRequestId == sent.request.clientRequestId)

        PendingBoxOpening.clear(defaults, locationId: "A", boxId: "b")
        #expect(PendingBoxOpening.load(defaults, locationId: "A", boxId: "b") == nil)
    }

    @Test("given the server knows the repeat as another opening, should say in Spanish that the first one opened")
    func alreadyOpened() throws {
        let body = Data(#"{"success":false,"code":"CLIENT_REQUEST_ID_REUSED","message":"This clientRequestId was already used"}"#.utf8)
        #expect(BoxOpening.alreadyOpenedText(try #require(NetworkError.from(statusCode: 409, body: body))) == "El primer intento sí abrió la caja. Este no abrió otra.")
        #expect(BoxOpening.alreadyOpenedText(NetworkError.httpError(statusCode: 409, message: "x")) == nil)
        #expect(BoxOpening.alreadyOpenedText(NetworkError.timeout) == nil)
    }

    @Test("given a box without an answer, should list it first even with none left")
    func order() {
        #expect(BoxOpening.order(boxes: 0, isPending: true) < BoxOpening.order(boxes: 3, isPending: false))
        #expect(BoxOpening.order(boxes: 3, isPending: false) < BoxOpening.order(boxes: 0, isPending: false))
    }

    @Test("should say what the server opened, not what this screen shows")
    func done() {
        let done = BoxOpened(boxes: 1, pieces: 20, box: "Agin C / 20 Tab", loose: "Agin tab", looseTotal: 32, store: "Oriente")
        #expect(done.title == "Abriste 1 caja de Agin C / 20 Tab")
        #expect(done.detail == "+20 piezas de Agin tab en Oriente. Ahora hay 32 sueltas.")
        let unknown = BoxOpened(boxes: 1, pieces: 1, box: "A", loose: "B", looseTotal: nil, store: "Oriente")
        #expect(unknown.detail == "+1 pieza de B en Oriente.")
        #expect(BoxOpened(boxes: 1, pieces: 1, box: "A", loose: "B", looseTotal: 1, store: "Oriente").detail == "+1 pieza de B en Oriente. Ahora hay 1 suelta.")
    }

    @Test("given an expired first box, should say when it expired")
    func blockedText() {
        #expect(opening([lot(1, received: 1, expires: -12)]).blockedText
            == "La caja que sale primero está por retirar (venció este mes): sus piezas tampoco se podrían vender. Regístrala como merma y después abre la siguiente.")
        #expect(opening([lot(1, received: 1, expires: 90)]).blockedText == nil)
    }

    @Test("given a write that failed, should tell a refusal from one that may be saved")
    func mayHaveCommitted() {
        let unsure: [NetworkError] = [.timeout, .networkUnavailable, .noData, .serverError(message: "502"), .cancelled, .queuedForSync,
                                      .unknown(URLError(.badServerResponse)), .decodingError(URLError(.cannotParseResponse)), .httpError(statusCode: 408, message: nil)]
        #expect(unsure.allSatisfy { NetworkError.mayHaveCommitted($0) })
        #expect(NetworkError.mayHaveCommitted(CancellationError()))
        let refused: [NetworkError] = [.httpError(statusCode: 409, message: "x"), .unauthorized(message: nil), .sessionExpired, .pinRequired, .invalidURL]
        #expect(!refused.contains { NetworkError.mayHaveCommitted($0) })
    }

    @Test("should word each box's row by what can be done")
    func rows() {
        #expect(BoxOpening.rowText(boxes: 3, pieces: 20) == "Hay 3 cajas · 20 piezas por caja")
        #expect(BoxOpening.rowText(boxes: 1, pieces: nil) == "Hay 1 caja · faltan las piezas por caja")
        #expect(BoxOpening.rowText(boxes: 0, pieces: 10) == "Sin cajas aquí")
    }

    @Test("should tell a box a sale opened from a sale with no box")
    func automatic() throws {
        let json = #"{"data":[{"kind":"opened","at":"2026-12-24T19:12:00Z","productName":"Agin C / 20 Tab","quantity":1,"paymentId":"p"},{"kind":"covered","at":"2026-12-24T19:12:00Z","productName":"Paracetamol suelto","quantity":2,"why":"sin caja"},{"kind":"other","at":"2026-12-24T19:12:00Z","productName":"X","quantity":2}]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode(AutomaticOpeningsResponse.self, from: Data(json.utf8)).data
        #expect(rows.map(\.figure) == ["−1 caja", "−2", "−2"])
        #expect(rows.map(\.isShort) == [false, true, false])
        #expect(rows[0].text.hasPrefix("Abierta por una venta · "))
        #expect(rows[1].text.hasPrefix("Se vendieron 2 sin piezas registradas (sin caja) · "))
    }
}
