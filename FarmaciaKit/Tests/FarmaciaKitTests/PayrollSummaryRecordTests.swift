import Foundation
import Testing
@testable import FarmaciaKit

// Shape: ops labor.service.ts PayrollSummary inside { success, data } (money are JSON numbers).
struct PayrollSummaryRecordTests {
    let json = """
    {"success":true,"data":{"teamMemberId":"tm1","period":{"startDate":"2026-11-16","endDate":"2026-11-22"},
     "hourlyRate":25,"currency":"MXN","totalWorkedMinutes":2519,"totalHours":41,"totalMinutes":59,"workedDays":6,
     "totalCost":1049.6,"stores":[
       {"locationId":"l1","locationName":"Oriente","workedMinutes":2101,"cost":875.43},
       {"locationId":"l2","locationName":"Farmacia Lolita","workedMinutes":418,"cost":174.17},
       {"locationId":null,"locationName":null,"workedMinutes":0,"cost":0}],
     "shifts":[{"shiftId":"s1","date":"2026-11-16"}]}}
    """

    @Test("given a payroll-summary, should decode the rate, total and one line per store")
    func decodes() throws {
        let s = try JSONDecoder().decode(PayrollSummaryEnvelope.self, from: Data(json.utf8)).data
        #expect(s.hourlyRate == Decimal(string: "25"))
        #expect(s.totalCost == Decimal(string: "1049.6"))
        #expect(s.stores.count == 3)
        #expect(s.stores[0].locationId == "l1")
        #expect(s.stores[0].workedMinutes == 2101)
        #expect(s.stores[1].cost == Decimal(string: "174.17"))
        #expect(s.stores[2].locationId == nil)
    }

    @Test("given the period, should read it as store days")
    func period() throws {
        let s = try JSONDecoder().decode(PayrollSummaryEnvelope.self, from: Data(json.utf8)).data
        #expect(s.periodStart == StoreDay(year: 2026, month: 11, day: 16))
        #expect(s.periodEnd == StoreDay(year: 2026, month: 11, day: 22))
    }
}

struct LastExpenseQueryTests {
    @Test("given a store, should ask for the newest paid expense of the type")
    func store() {
        #expect(ExpenseQuery.last(type: .rent, locationId: "l1", general: false)
                == ["type": "RENT", "isPaid": "true", "limit": "1", "locationId": "l1"])
    }
    @Test("given general, should use scope=general and no locationId")
    func general() {
        #expect(ExpenseQuery.last(type: .professional, locationId: "l1", general: true)
                == ["type": "PROFESSIONAL", "isPaid": "true", "limit": "1", "scope": "general"])
    }
}
