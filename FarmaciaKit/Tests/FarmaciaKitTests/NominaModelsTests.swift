import Foundation
import Testing
@testable import FarmaciaKit

// S24 step 1: payroll-summary's shifts[], active-shifts and the shift PUT answer (ops labor.service.ts).
struct NominaModelsTests {
    static let summaryJSON = """
    {"success":true,"data":{"teamMemberId":"jaq","period":{"startDate":"2026-11-16","endDate":"2026-11-22"},
     "hourlyRate":25,"currency":"USD","totalWorkedMinutes":816,"totalHours":13,"totalMinutes":36,"workedDays":2,
     "totalCost":340,"stores":[],"shifts":[
      {"shiftId":"s1","date":"2026-11-16","startAt":"2026-11-16T08:00:00-06:00","endAt":"2026-11-16T14:48:00-06:00",
       "status":"CLOSED","workedMinutes":408,"hours":6,"minutes":48,"hourlyRate":25,"currency":"USD","cost":192.5,
       "jobTitle":null,"locationId":"ori","locationName":"Oriente"},
      {"shiftId":"s2","date":"2026-11-23","startAt":"2026-11-23T14:00:00Z","endAt":null,
       "status":"OPEN","workedMinutes":102,"hours":1,"minutes":42,"hourlyRate":25,"currency":"USD","cost":42.5,
       "jobTitle":null,"locationId":null,"locationName":null}]}}
    """

    func shifts() throws -> [PayrollSummaryRecord.Shift] {
        try JSONDecoder().decode(PayrollSummaryEnvelope.self, from: Data(Self.summaryJSON.utf8)).data.shifts
    }

    @Test("given a shift with cost 192.5, cost should be exactly 192.50")
    func cost() throws {
        #expect(try shifts()[0].cost == Decimal(string: "192.50"))
        #expect(try shifts()[0].hourlyRate == 25)
    }

    @Test("given endAt null, the shift should be open")
    func open() throws {
        let s = try shifts()
        #expect(s[0].isOpen == false)
        #expect(s[1].isOpen == true)
        #expect(s[1].endAt == nil)
        #expect(s[1].locationId == nil)
    }

    @Test("given startAt with -06:00, the store-clock time should read 8:00 a.m. whatever the phone's zone")
    func storeClock() throws {
        let s = try shifts()
        #expect(StoreClock.time(s[0].startAt) == "8:00 a.m.")
        #expect(StoreClock.time(s[0].endAt!) == "2:48 p.m.")
        // A UTC timestamp is the same instant: 14:00Z = 8:00 a.m. in Mexico City.
        #expect(StoreClock.time(s[1].startAt) == "8:00 a.m.")
        #expect(s[0].day == StoreDay(year: 2026, month: 11, day: 16))
    }

    @Test("given an old fixture with a shift that has only an id, the summary should still decode")
    func lenient() throws {
        let json = """
        {"data":{"teamMemberId":"t","period":{"startDate":"2026-11-16","endDate":"2026-11-22"},"hourlyRate":0,
         "totalCost":0,"shifts":[{"shiftId":"s1","date":"2026-11-16"}]}}
        """
        let s = try JSONDecoder().decode(PayrollSummaryEnvelope.self, from: Data(json.utf8)).data
        #expect(s.shifts.isEmpty)
    }

    @Test("given an active shift with name null, it should decode and read Sin nombre en Square")
    func activeShift() throws {
        let json = """
        {"success":true,"data":[{"teamMemberId":"mar","name":null,"locationId":"ori","startAt":"2026-11-23T14:55:00-06:00"}]}
        """
        let rows = try JSONDecoder().decode(ActiveShiftsEnvelope.self, from: Data(json.utf8)).data
        #expect(rows.count == 1)
        #expect(rows[0].displayName == "Sin nombre en Square")
        #expect(StoreClock.time(rows[0].startAt) == "2:55 p.m.")
    }

    @Test("given the PUT answer from today's API (no store) or ops O3 (with store), both should decode")
    func putAnswer() throws {
        let old = """
        {"success":true,"message":"Shift updated","data":{"shiftId":"s1","date":"2026-11-16",
         "startAt":"2026-11-16T08:00:00-06:00","endAt":"2026-11-16T14:57:00-06:00","status":"CLOSED",
         "workedMinutes":417,"hourlyRate":25,"cost":173.75}}
        """
        let new = old.replacingOccurrences(of: "\"cost\":173.75", with: "\"cost\":173.75,\"locationId\":\"ori\",\"locationName\":\"Oriente\"")
        let a = try JSONDecoder().decode(ShiftEnvelope.self, from: Data(old.utf8)).data
        let b = try JSONDecoder().decode(ShiftEnvelope.self, from: Data(new.utf8)).data
        #expect(a.locationId == nil)
        #expect(b.locationId == "ori")
        #expect(a.cost == Decimal(string: "173.75"))
    }

    @Test("given an instant, RFC3339 should use the store's offset, seconds 00")
    func rfc3339() throws {
        let s = try shifts()
        #expect(StoreClock.rfc3339(s[0].endAt!.addingTimeInterval(9 * 60 + 30)) == "2026-11-16T14:57:00-06:00")
    }
}
