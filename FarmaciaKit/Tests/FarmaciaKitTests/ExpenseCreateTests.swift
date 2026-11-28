import Foundation
import Testing
@testable import FarmaciaKit

private func json<T: Encodable>(_ v: T) throws -> [String: Any] {
    let data = try JSONEncoder().encode(v)
    return try JSONSerialization.jsonObject(with: data) as! [String: Any]
}

private func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(text.utf8))
}

struct ExpenseCreateBodyTests {
    @Test("given the session store, should leave locationId out; given general, should send null")
    func scope() throws {
        let a = try json(CreateExpenseBody(type: .supplies, amount: 100, date: "2026-11-28"))
        #expect(a["locationId"] == nil)
        let g = try json(CreateExpenseBody(scope: .general, type: .rent, amount: 100, date: "2026-11-28"))
        #expect(g["locationId"] is NSNull)
        let s = try json(CreateExpenseBody(scope: .store("loc-1"), type: .rent, amount: 100, date: "2026-11-28"))
        #expect(s["locationId"] as? String == "loc-1")
    }

    @Test("should send the amount as a JSON number and the type's API name")
    func amountNumber() throws {
        let b = try json(CreateExpenseBody(type: .bankFees, amount: Decimal(string: "8500.50")!, date: "2026-11-28", clientRequestId: "r1"))
        #expect(b["amount"] is NSNumber)
        #expect((b["amount"] as? NSNumber)?.doubleValue == 8500.5)
        #expect(b["type"] as? String == "BANK_FEES")
        #expect(b["isPaid"] as? Bool == true)
        #expect(b["clientRequestId"] as? String == "r1")
    }

    @Test("given an owed expense for December, should send isPaid false, the period and no paidAt")
    func owed() throws {
        let b = try json(CreateExpenseBody(type: .rent, amount: 1, date: "2026-11-28", periodStart: "2026-12-01", periodEnd: "2026-12-31", isPaid: false))
        #expect(b["isPaid"] as? Bool == false)
        #expect(b["periodStart"] as? String == "2026-12-01")
        #expect(b["paidAt"] == nil)
    }

    @Test("payroll body carries the person's total and the week")
    func payroll() throws {
        let b = try json(CreatePayrollExpenseBody(teamMemberId: "tm", periodStart: "2026-11-16", periodEnd: "2026-11-22", amount: Decimal(string: "1049.60")!, date: "2026-11-28", clientRequestId: "r"))
        #expect(b["teamMemberId"] as? String == "tm")
        #expect((b["amount"] as? NSNumber)?.doubleValue == 1049.6)
        #expect(b["reference"] == nil)
    }

    @Test("given a general biweekly rule, should send null location, freq and weekday")
    func rule() throws {
        let b = try json(CreateRecurringRuleBody(scope: .general, name: "Renta", type: .rent, amount: 8500, freq: .biweekly, weekday: 1, startDate: "2026-11-23", remindDaysBefore: 3, remindTime: "09:00"))
        #expect(b["locationId"] is NSNull)
        #expect(b["freq"] as? String == "BIWEEKLY")
        #expect(b["kind"] as? String == "FIXED")
        #expect(b["periodRule"] as? String == "DUE_MONTH")
        #expect(b["weekday"] as? Int == 1)
        #expect(b["dayOfMonth"] == nil)
        #expect(b["remindDaysBefore"] as? Int == 3)
    }
}

struct ExpenseCreateDecodeTests {
    private let row = #"{"id":"e1","locationId":"l1","type":"PAYROLL","amount":"875.43","date":"2026-11-28T06:00:00.000Z","isPaid":true}"#

    @Test("should decode the created expense")
    func created() throws {
        let r = try decode(CreateExpenseResponse.self, #"{"success":true,"message":"ok","data":\#(row)}"#)
        #expect(r.data.id == "e1")
        #expect(r.data.amount == Decimal(string: "875.43"))
    }

    @Test("should decode one expense per store from payroll")
    func payroll() throws {
        let r = try decode(PayrollExpenseResponse.self, #"{"success":true,"data":{"expenses":[\#(row),\#(row)]}}"#)
        #expect(r.data.expenses.count == 2)
    }

    @Test("should decode the created rule")
    func rule() throws {
        let r = try decode(CreateRecurringRuleResponse.self, #"{"success":true,"data":{"id":"r1","locationId":null,"type":"RENT","name":"Renta","kind":"FIXED","amount":"8500","freq":"MONTHLY","dayOfMonth":23,"periodRule":"DUE_MONTH","autoPaid":false}}"#)
        #expect(r.data.locationId == nil)
        #expect(r.data.freq == .monthly)
    }

    @Test("should decode team members with their stores, and tolerate missing names and locations")
    func team() throws {
        let r = try decode(TeamMembersListResponse.self, #"{"success":true,"count":2,"data":[{"id":"a","givenName":"Jaquelín","familyName":"R","fullName":"","status":"ACTIVE","locations":[{"locationId":"l1","locationName":"Oriente"}]},{"id":"b","fullName":"Luis P"}]}"#)
        #expect(r.data[0].displayName == "Jaquelín R")
        #expect(r.data[0].locations.first?.locationName == "Oriente")
        #expect(r.data[1].displayName == "Luis P")
        #expect(r.data[1].locations.isEmpty)
    }

    @Test("should decode the payroll summary by store")
    func summary() throws {
        let r = try decode(PayrollWeekSummaryResponse.self, #"{"success":true,"data":{"teamMemberId":"a","hourlyRate":25,"totalCost":1049.6,"shifts":[],"stores":[{"locationId":"l1","locationName":"Oriente","workedMinutes":2101,"cost":875.43},{"locationId":null,"locationName":null,"workedMinutes":418,"cost":174.17}]}}"#)
        #expect(r.data.stores.count == 2)
        #expect(r.data.stores[0].workedMinutes == 2101)
        #expect(r.data.stores[1].locationId == nil)
        #expect(r.data.hourlyRate == 25)
    }

    @Test("queries: last expense asks for one row of the type; payroll summary names the week")
    func queries() {
        #expect(GastoNuevoQuery.lastExpense(type: .rent, locationId: "l1") == ["type": "RENT", "limit": "1", "locationId": "l1"])
        #expect(GastoNuevoQuery.lastExpense(type: .rent, locationId: "l1", general: true) == ["type": "RENT", "limit": "1", "scope": "general"])
        let q = GastoNuevoQuery.payrollSummary(teamMemberId: "a", from: StoreDay(year: 2026, month: 11, day: 16), to: StoreDay(year: 2026, month: 11, day: 22))
        #expect(q == ["teamMemberId": "a", "startDate": "2026-11-16", "endDate": "2026-11-22"])
    }
}
