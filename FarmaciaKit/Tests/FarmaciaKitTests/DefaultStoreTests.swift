import Foundation
import Testing
@testable import FarmaciaKit

@Suite("Default store")
struct DefaultStoreTests {
    private let stores = ["lolita", "oriente"]

    @Test("Without a choice, the phone's store stays open")
    func noChoice() {
        #expect(DefaultStore.toOpen(saved: nil, accessible: stores, current: "lolita") == nil)
    }

    @Test("The chosen store opens when it isn't the one open")
    func opensChosen() {
        #expect(DefaultStore.toOpen(saved: "oriente", accessible: stores, current: "lolita") == "oriente")
        #expect(DefaultStore.toOpen(saved: "oriente", accessible: stores, current: "oriente") == nil)
    }

    @Test("A store the person can no longer open is ignored")
    func lostAccess() {
        #expect(DefaultStore.toOpen(saved: "centro", accessible: stores, current: "lolita") == nil)
    }

    @Test("A person who isn't assigned to the phone's store goes to theirs")
    func notAssignedToPhoneStore() {
        #expect(DefaultStore.toOpen(saved: "oriente", accessible: stores, current: nil) == "oriente")
    }

    @Test("Each person has their own choice, and clearing one leaves the others")
    func perPerson() {
        let saved = DefaultStore.choosing("oriente", for: "ana", in: ["luis": "lolita"])
        #expect(saved == ["ana": "oriente", "luis": "lolita"])
        #expect(DefaultStore.choosing(nil, for: "ana", in: saved) == ["luis": "lolita"])
    }

    @Test("Only a clear refusal of the switch keeps the phone's store; a lost answer or an ended session fails the sign-in")
    func failedSwitch() throws {
        #expect(DefaultStore.staysInPhoneStore(after: .unauthorized(message: "No tienes acceso a esta sucursal")))
        #expect(DefaultStore.staysInPhoneStore(after: .httpError(statusCode: 404, message: nil)))
        for error in [NetworkError.timeout, .networkUnavailable, .serverError(message: ""), .sessionExpired, .deviceNotActivated] {
            #expect(!DefaultStore.staysInPhoneStore(after: error))
        }
        // Deactivated between the PIN and the switch: that code ends the session too.
        let inactive = try #require(NetworkError.from(statusCode: 401, body: Data(#"{"code":"EMPLOYEE_INACTIVE","message":"x"}"#.utf8)))
        #expect(!DefaultStore.staysInPhoneStore(after: inactive))
    }
}
