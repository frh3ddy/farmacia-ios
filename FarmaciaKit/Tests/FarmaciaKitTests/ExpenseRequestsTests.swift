import Foundation
import Testing
@testable import FarmaciaKit

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

struct ExpenseQueryTests {
    @Test("given Por pagar for a store, should ask for the next 30 days of that store")
    func upcomingStore() {
        #expect(ExpenseQuery.upcoming(locationId: "loc-oriente") == ["locationId": "loc-oriente", "days": "30"])
    }

    @Test("given the general scope, should send scope=general and no store")
    func upcomingGeneral() {
        #expect(ExpenseQuery.upcoming(locationId: nil, general: true) == ["scope": "general", "days": "30"])
    }

    @Test("given a month, should ask for its first and last day and the 500-row maximum (the API defaults to 100)")
    func monthStore() {
        let q = ExpenseQuery.month(MonthYear(year: 2026, month: 11), locationId: "loc-oriente")
        #expect(q == ["locationId": "loc-oriente", "startDate": "2026-11-01", "endDate": "2026-11-30", "limit": "500"])
    }

    @Test("given February in a leap year and the general scope, should end on the 29th and send scope=general")
    func monthGeneral() {
        let q = ExpenseQuery.month(MonthYear(year: 2028, month: 2), locationId: nil, general: true)
        #expect(q == ["scope": "general", "startDate": "2028-02-01", "endDate": "2028-02-29", "limit": "500"])
    }

    @Test("given the rules call, should send the store or the general scope")
    func rules() {
        #expect(ExpenseQuery.rules(locationId: "loc-oriente") == ["locationId": "loc-oriente"])
        #expect(ExpenseQuery.rules(locationId: nil, general: true) == ["scope": "general"])
    }

    @Test("should build the pay path from the occurrence id, colon kept")
    func payPath() {
        #expect(ExpenseQuery.payPath(occurrenceId: "r1:2026-12-01") == "/expenses/upcoming/r1:2026-12-01/pay")
    }
}

struct ExpenseEnvelopeTests {
    @Test("given GET /expenses, should decode the list with a general row")
    func list() throws {
        let json = """
        {"success":true,"count":2,"data":[
         {"id":"e1","locationId":"loc-oriente","type":"RENT","amount":"8500","date":"2026-11-01T18:00:00.000Z","isPaid":true,"createdByName":"Fredy"},
         {"id":"e2","locationId":null,"type":"PROFESSIONAL","amount":"2500","date":"2026-11-10T18:00:00.000Z","isPaid":true}]}
        """
        let r = try decode(ExpenseListEnvelope.self, json)
        #expect(r.data.map(\.id) == ["e1", "e2"])
        #expect(r.data[1].locationId == nil)
    }

    @Test("given one malformed row, should fail the whole list rather than hide an expense")
    func malformed() {
        let json = #"{"success":true,"data":[{"id":"e1","amount":"x","date":"2026-11-01T18:00:00.000Z"}]}"#
        #expect(throws: DecodingError.self) { try decode(ExpenseListEnvelope.self, json) }
    }

    @Test("given GET /expenses/recurring, should decode the rules")
    func rules() throws {
        let json = """
        {"success":true,"data":[{"id":"r1","locationId":"loc-oriente","type":"RENT","name":"Renta","kind":"FIXED","amount":"8500",
         "freq":"MONTHLY","dayOfMonth":1,"periodRule":"DUE_MONTH","autoPaid":false}]}
        """
        let r = try decode(RecurringRulesEnvelope.self, json)
        #expect(r.data.first?.name == "Renta")
    }

    @Test("given POST pay, should decode the expenses it booked")
    func pay() throws {
        let json = """
        {"success":true,"data":{"expenses":[
         {"id":"e9","locationId":"loc-oriente","type":"RENT","amount":"8500","date":"2026-11-23T18:00:00.000Z","isPaid":true,
          "periodStart":"2026-12-01T00:00:00.000Z","periodEnd":"2026-12-31T00:00:00.000Z"}]}}
        """
        let r = try decode(PayResponse.self, json)
        #expect(r.data.expenses.count == 1)
        #expect(r.data.expenses[0].amount == 8500)
    }

    @Test("given a pay body, should encode exactly the fields the API reads, with no nulls")
    func payBody() throws {
        let body = PayRequest(date: "2026-11-23", amount: Decimal(string: "1450.5"), reference: nil, clientRequestId: "abc")
        let text = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        #expect(!text.contains("null"))
        #expect(text.contains("\"clientRequestId\":\"abc\""))
        #expect(text.contains("\"date\":\"2026-11-23\""))
    }
}
