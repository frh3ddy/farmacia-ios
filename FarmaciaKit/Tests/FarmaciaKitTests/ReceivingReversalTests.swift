import Foundation
import Testing
@testable import FarmaciaKit

struct ReceivingReversalTests {
    @Test("given the API refusing an undo by code, should come through as a refusal with the code and the API's Spanish")
    func refusals() {
        for code in ["RECEIVING_REVERSAL_EXPIRED", "RECEIVING_ALREADY_USED"] {
            let body = #"{"success":false,"code":"\#(code)","message":"No se puede deshacer."}"#
            let error = NetworkError.from(statusCode: 409, body: Data(body.utf8)) ?? NetworkError.noData
            guard case .refused(let refusal) = error else { Issue.record("not a refusal: \(error)"); return }
            #expect(refusal.code == code)
            #expect(refusal.message == "No se puede deshacer.")
        }
    }

    @Test("given a success without squareSync (the receiving never reached Square), should decode and not read as a Square failure")
    func decodesWithoutSquare() throws {
        let body = #"{"success":true,"message":"ok","data":{"receivingId":"r1","productId":"p1","locationId":"l1","quantity":5,"alreadyReversed":false,"inventoryTotal":12}}"#
        let response = try JSONDecoder().decode(ReceivingReversalResponse.self, from: Data(body.utf8))
        #expect(response.data.receivingId == "r1")
        #expect(response.data.quantity == 5)
        #expect(response.data.inventoryTotal == 12)
        #expect(response.data.alreadyReversed == false)
        #expect(response.data.squareFailed == false)
    }

    @Test("given squareSync synced:false, should say Square failed; a retry's alreadyReversed still decodes")
    func squareFailure() throws {
        let body = #"{"success":true,"data":{"receivingId":"r1","productId":"p1","locationId":"l1","quantity":5,"alreadyReversed":true,"inventoryTotal":12,"squareSync":{"synced":false,"error":"timeout"}}}"#
        let response = try JSONDecoder().decode(ReceivingReversalResponse.self, from: Data(body.utf8))
        #expect(response.data.alreadyReversed)
        #expect(response.data.squareFailed)
    }

    @Test("given the API's message ('Recepción deshecha (sincronizado con Square)'), should keep it for the toast; a body without one still decodes")
    func keepsMessage() throws {
        let with = #"{"success":true,"message":"Recepción deshecha (sincronizado con Square)","data":{"receivingId":"r1","productId":"p1","locationId":"l1","quantity":5,"alreadyReversed":false,"inventoryTotal":12,"squareSync":{"synced":true}}}"#
        let response = try JSONDecoder().decode(ReceivingReversalResponse.self, from: Data(with.utf8))
        #expect(response.message == "Recepción deshecha (sincronizado con Square)")
        #expect(response.data.squareFailed == false)
        let without = #"{"success":true,"data":{"receivingId":"r1","productId":"p1","locationId":"l1","quantity":5,"alreadyReversed":false,"inventoryTotal":12}}"#
        #expect(try JSONDecoder().decode(ReceivingReversalResponse.self, from: Data(without.utf8)).message == nil)
    }
}

struct ReceivingReversalOutcomeTests {
    private func refusal(_ code: String, _ message: String) -> NetworkError {
        NetworkError.from(statusCode: 409, body: Data(#"{"success":false,"code":"\#(code)","message":"\#(message)"}"#.utf8)) ?? .noData
    }
    private func response(squareSync: String = "", already: Bool = false, message: String? = "Recepción deshecha") throws -> ReceivingReversalResponse {
        let msg = message.map { #""message":"\#($0)","# } ?? ""
        let body = #"{"success":true,\#(msg)"data":{"receivingId":"r1","productId":"p1","locationId":"l1","quantity":5,"alreadyReversed":\#(already),"inventoryTotal":12\#(squareSync)}}"#
        return try JSONDecoder().decode(ReceivingReversalResponse.self, from: Data(body.utf8))
    }

    @Test("given a success, should be undone with the API's line, and a retry that finds it already undone is the same")
    func undone() throws {
        #expect(ReceivingReversalOutcome(response: try response()) == .undone(message: "Recepción deshecha", squareFailed: false))
        #expect(ReceivingReversalOutcome(response: try response(already: true)) == .undone(message: "Recepción deshecha", squareFailed: false))
    }

    @Test("given Square refusing the decrease, the undo still stands but says Square is off")
    func squareOff() throws {
        let outcome = ReceivingReversalOutcome(response: try response(squareSync: #","squareSync":{"synced":false,"error":"timeout"}"#))
        #expect(outcome == .undone(message: "Recepción deshecha", squareFailed: true))
    }

    @Test("given the two refusals, should tell too late from already used, by code, with the API's Spanish")
    func refusals() {
        #expect(ReceivingReversalOutcome(error: refusal("RECEIVING_REVERSAL_EXPIRED", "Pasó más de una hora."), fallback: "x") == .tooLate("Pasó más de una hora."))
        #expect(ReceivingReversalOutcome(error: refusal("RECEIVING_ALREADY_USED", "Ya se vendió parte."), fallback: "x") == .alreadyUsed("Ya se vendió parte."))
    }

    @Test("given any other failure (offline, server), should fail with its reason or the fallback, and keep the button")
    func otherFailures() {
        #expect(ReceivingReversalOutcome(error: NetworkError.networkUnavailable, fallback: "No se pudo deshacer").message.isEmpty == false)
        #expect(ReceivingReversalOutcome(error: URLError(.badURL), fallback: "No se pudo deshacer") == .failed("No se pudo deshacer"))
        #expect(!ReceivingReversalOutcome.failed("x").endsOffer)
    }

    @Test("given too late or already used, the Deshacer button should go away; undone ends it too")
    func endsOffer() {
        #expect(ReceivingReversalOutcome.tooLate("x").endsOffer)
        #expect(ReceivingReversalOutcome.alreadyUsed("x").endsOffer)
        #expect(ReceivingReversalOutcome.undone(message: nil, squareFailed: false).endsOffer)
    }

    @Test("given the 60-minute window, should offer Deshacer until then by the receiving's own time (the server still decides)")
    func window() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        #expect(ReceivingReversalOutcome.isOffered(receivedAt: t, now: t.addingTimeInterval(59 * 60)))
        #expect(!ReceivingReversalOutcome.isOffered(receivedAt: t, now: t.addingTimeInterval(61 * 60)))
    }

    @Test("given the undo path, should never be queued for a later replay: it must reach the server now")
    func neverQueued() {
        #expect(!OfflineReplay.isReplaySafe(method: "POST", path: "/inventory/receive/r1/reverse"))
    }
}
