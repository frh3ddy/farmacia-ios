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
        #expect(o.note?.tone == .neutral)
        o.setCount(2)
        #expect(o.note?.tone == .caution && o.note?.text.hasPrefix("Las piezas vencen en 40 d (") == true)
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
        o.markMayHaveOpened()
        o.setCount(3)
        #expect(o.count == 2 && o.mayHaveOpened && o.request.clientRequestId == first)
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
