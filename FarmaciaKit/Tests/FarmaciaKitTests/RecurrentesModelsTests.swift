import Foundation
import Testing
@testable import FarmaciaKit

// S23 step 1: the rule fields Recurrentes needs and GET /expenses/payroll-config.

struct RecurrentesModelsTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    @Test("given the API's rule JSON with remindDaysBefore null, the reminder should be none; start, time and pause should decode")
    func ruleFields() throws {
        let json = """
        [{"id":"r1","locationId":"loc-oriente","type":"UTILITIES","name":"Luz","vendor":"CFE","kind":"VARIES","amount":null,
          "freq":"BIMONTHLY","dayOfMonth":25,"weekday":null,"startDate":"2026-01-25T00:00:00.000Z","periodRule":"BILL_MONTHS",
          "remindDaysBefore":null,"remindTime":null,"autoPaid":false,"paused":true},
         {"id":"r2","locationId":"loc-oriente","type":"RENT","name":"Renta","vendor":null,"kind":"FIXED","amount":"8500",
          "freq":"MONTHLY","dayOfMonth":1,"weekday":null,"startDate":"2026-12-01","periodRule":"DUE_MONTH",
          "remindDaysBefore":3,"remindTime":"09:00","autoPaid":false,"paused":false}]
        """
        let rules = try decode([RecurringRule].self, json)
        #expect(rules[0].remindDaysBefore == nil)
        #expect(rules[0].paused)
        #expect(rules[0].startDate == StoreDay(year: 2026, month: 1, day: 25))
        #expect(rules[1].remindDaysBefore == 3)
        #expect(rules[1].remindTime == "09:00")
        #expect(!rules[1].paused)
    }

    @Test("given mode SALARY, it should decode as unknown without failing the list; no fixedAmount is nil, no included is true")
    func payrollConfig() throws {
        let json = """
        {"success":true,"data":[
          {"teamMemberId":"dol","included":true,"mode":"FIXED","fixedAmount":"1000","homeLocationId":"loc-oriente"},
          {"teamMemberId":"x","included":false,"mode":"SALARY","fixedAmount":null,"homeLocationId":null},
          {"teamMemberId":"y","mode":"HOURS"}]}
        """
        let rows = try decode(PayrollConfigEnvelope.self, json).data
        #expect(rows.map(\.mode) == [.fixed, .unknown, .hours])
        #expect(rows[0].fixedAmount == Decimal(1000))
        #expect(rows[0].homeLocationId == "loc-oriente")
        #expect(rows[1].fixedAmount == nil)
        #expect(!rows[1].included)
        #expect(rows[2].included)
    }
}
