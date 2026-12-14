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
}
