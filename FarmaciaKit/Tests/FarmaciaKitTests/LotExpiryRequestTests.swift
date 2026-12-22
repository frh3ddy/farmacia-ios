import Foundation
import Testing
@testable import FarmaciaKit

@Suite struct LotExpiryRequestTests {
    private func json(_ request: LotExpiryRequest?) throws -> String {
        String(decoding: try JSONEncoder().encode(try #require(request)), as: UTF8.self)
    }

    /// A stored expiry: a calendar day at UTC midnight, as the API sends it.
    private let march15 = ISO8601DateFormatter().date(from: "2027-03-15T00:00:00Z")!

    @Test func givenAPickedMonth_shouldSendItsFirstDay() throws {
        let request = LotExpiryRequest.make(picked: MonthYear(year: 2027, month: 5), current: march15)
        #expect(try json(request) == #"{"expiryDate":"2027-05-01"}"#)
    }

    @Test func givenTheDateWasCleared_shouldSendAnExplicitNull() throws {
        let request = LotExpiryRequest.make(picked: nil, current: march15)
        #expect(try json(request) == #"{"expiryDate":null}"#)
    }

    @Test func givenTheSameMonth_shouldSendNothing_soTheStoredDayIsKept() {
        #expect(LotExpiryRequest.make(picked: MonthYear(year: 2027, month: 3), current: march15) == nil)
        #expect(LotExpiryRequest.make(picked: nil, current: nil) == nil)
    }
}
