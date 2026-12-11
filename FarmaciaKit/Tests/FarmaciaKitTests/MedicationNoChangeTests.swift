import Foundation
import Testing
@testable import FarmaciaKit

struct MedicationNoChangeTests {
    @Test("given a relink refused NO_CHANGE (same definition, a different name or dose the match ignores), should show the API's Spanish, by code")
    func noChange() {
        let body = #"{"success":false,"code":"NO_CHANGE","message":"Para cambiar la dosis cambia la concentración o los principios."}"#
        let error = NetworkError.from(statusCode: 400, body: Data(body.utf8)) ?? NetworkError.noData
        guard case .refused(let refusal) = error else { Issue.record("not a refusal: \(error)"); return }
        #expect(refusal.code == "NO_CHANGE")
        #expect(MedicationLink.message(for: error) == "Para cambiar la dosis cambia la concentración o los principios.")
    }
}
