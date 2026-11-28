import Foundation
import Testing
@testable import FarmaciaKit

// Fixtures follow ops main 4f67b12's serializers: GET /expenses (expense.controller.ts listExpenses,
// createdByName from #23), GET /expenses/upcoming (recurring-expense.service.ts upcoming, rate and
// otherStores from #22), GET /expenses/recurring (withAmount). Prisma @db.Date comes back as UTC midnight.

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

struct ExpenseRecordTests {
    let generalJSON = """
    {"id":"e1","locationId":null,"type":"PROFESSIONAL","amount":"2500","date":"2026-11-10T18:00:00.000Z",
     "periodStart":"2026-11-01T00:00:00.000Z","periodEnd":"2026-11-30T00:00:00.000Z","teamMemberId":null,
     "recurringExpenseId":"r9","occurrenceDate":"2026-11-10T00:00:00.000Z","description":"Contador","vendor":"Despacho Ruiz",
     "reference":null,"isPaid":true,"paidAt":null,"notes":null,"createdBy":"emp1","createdAt":"2026-11-10T18:00:01.123Z",
     "clientRequestId":null,"location":null,"createdByName":"Fredy"}
    """

    @Test("given a general expense (locationId null), should decode with no store, the exact amount and its period")
    func general() throws {
        let e = try decode(ExpenseRecord.self, generalJSON)
        #expect(e.locationId == nil)
        #expect(e.amount == Decimal(string: "2500"))
        #expect(e.periodStart == StoreDay(year: 2026, month: 11, day: 1))
        #expect(e.periodEnd == StoreDay(year: 2026, month: 11, day: 30))
        #expect(e.occurrenceDate == StoreDay(year: 2026, month: 11, day: 10))
        #expect(e.recurringExpenseId == "r9")
        #expect(e.createdByName == "Fredy")
        #expect(e.type == .professional)
    }

    @Test("given a store expense with no period and a cents amount, should keep the amount exact and the period empty")
    func storeNoPeriod() throws {
        let json = """
        {"id":"e2","locationId":"loc-oriente","type":"PAYROLL","amount":"584.07","date":"2026-11-02T18:00:00.000Z",
         "periodStart":null,"periodEnd":null,"teamMemberId":"tm1","recurringExpenseId":null,"occurrenceDate":null,
         "isPaid":true,"createdAt":"2026-11-02T18:00:00.000Z"}
        """
        let e = try decode(ExpenseRecord.self, json)
        #expect(e.locationId == "loc-oriente")
        #expect(e.amount == Decimal(string: "584.07"))
        #expect(e.periodStart == nil)
        #expect(e.teamMemberId == "tm1")
        #expect(e.createdByName == nil)
    }

    @Test("given type FUEL (not in this app yet), should decode .unknown instead of failing")
    func unknownType() throws {
        let json = generalJSON.replacingOccurrences(of: "\"PROFESSIONAL\"", with: "\"FUEL\"")
        #expect(try decode(ExpenseRecord.self, json).type == .unknown)
    }

    @Test("ExpenseCategory.allCases should list the twelve API types, not .unknown")
    func allCases() {
        #expect(ExpenseCategory.allCases.count == 12)
        #expect(!ExpenseCategory.allCases.contains(.unknown))
        #expect(ExpenseCategory(rawValue: "BANK_FEES") == .bankFees)
    }
}

struct UpcomingExpenseTests {
    let fixed = """
    {"id":"r1:2026-12-01","ruleId":"r1","dueDate":"2026-12-01","overdue":false,"autoPaid":false,"name":"Renta",
     "type":"RENT","vendor":"Sr. Gómez","locationId":"loc-oriente","kind":"FIXED","periodStart":"2026-12-01",
     "periodEnd":"2026-12-31","remind":{"daysBefore":3,"time":"09:00"},"amount":"8500","amountIsEstimate":false}
    """

    @Test("given a FIXED bill, should decode its due date, period, amount and reminder")
    func fixedBill() throws {
        let u = try decode(UpcomingExpense.self, fixed)
        #expect(u.id == "r1:2026-12-01")
        #expect(u.dueDate == StoreDay(year: 2026, month: 12, day: 1))
        #expect(u.kind == .fixed)
        #expect(u.type == .rent)
        #expect(u.amount == Decimal(8500))
        #expect(u.periodEnd == StoreDay(year: 2026, month: 12, day: 31))
        #expect(u.remind?.daysBefore == 3)
        #expect(u.payroll == nil)
    }

    @Test("given kind QUARTERLY, should decode .unknown instead of failing")
    func unknownKind() throws {
        let json = fixed.replacingOccurrences(of: "\"FIXED\"", with: "\"QUARTERLY\"")
        #expect(try decode(UpcomingExpense.self, json).kind == .unknown)
    }

    @Test("given a payroll occurrence while Square is down, should decode amount nil, payroll nil and hasPayments")
    func payrollUnavailable() throws {
        let json = """
        {"success":true,"payrollUnavailable":true,"data":[
         {"id":"r2:2026-11-23","ruleId":"r2","dueDate":"2026-11-23","overdue":false,"autoPaid":false,"name":"Nómina",
          "type":"PAYROLL","vendor":null,"locationId":"loc-oriente","kind":"PAYROLL","periodStart":"2026-11-16",
          "periodEnd":"2026-11-22","remind":null,"amount":null,"amountIsEstimate":true,"payroll":null,"hasPayments":true}]}
        """
        let r = try decode(UpcomingResponse.self, json)
        #expect(r.payrollUnavailable)
        let u = try #require(r.data.first)
        #expect(u.kind == .payroll)
        #expect(u.amount == nil)
        #expect(u.payroll == nil)
        #expect(u.hasPayments == true)
    }

    @Test("given payroll people, should decode each one's minutes, amount, rate and other stores")
    func payrollPeople() throws {
        let json = """
        {"id":"r2:2026-11-30","ruleId":"r2","dueDate":"2026-11-30","overdue":false,"autoPaid":false,"name":"Nómina",
         "type":"PAYROLL","vendor":null,"locationId":"loc-oriente","kind":"PAYROLL","periodStart":"2026-11-23",
         "periodEnd":"2026-11-29","remind":null,"amount":"1050.25","amountIsEstimate":true,"payroll":[
          {"teamMemberId":"tm1","name":"Jaquelín Pérez","mode":"HOURS","minutes":2101,"amount":"875.42","rate":"25",
           "otherStores":[{"locationId":"loc-lolita","locationName":"Farmacia Lolita","minutes":418,"amount":"174.17"}]},
          {"teamMemberId":"tm2","name":"Dolores","mode":"FIXED","minutes":0,"amount":"174.83","rate":null,"otherStores":[]}]}
        """
        let u = try decode(UpcomingExpense.self, json)
        let people = try #require(u.payroll)
        #expect(people.map(\.name) == ["Jaquelín Pérez", "Dolores"])
        #expect(people[0].minutes == 2101)
        #expect(people[0].rate == Decimal(25))
        #expect(people[0].mode == .hours)
        #expect(people[0].otherStores.first?.amount == Decimal(string: "174.17"))
        #expect(people[0].otherStores.first?.locationName == "Farmacia Lolita")
        #expect(people[1].mode == .fixed)
        #expect(people[1].rate == nil)
        #expect(u.hasPayments == nil)
    }
}

struct RecurringRuleTests {
    @Test("given rules from GET /expenses/recurring, should decode frequency, day and period rule, unknown ones as .unknown")
    func rules() throws {
        let json = """
        [{"id":"r1","locationId":"loc-oriente","type":"UTILITIES","name":"Luz","vendor":"CFE","kind":"VARIES","amount":null,
          "freq":"BIMONTHLY","dayOfMonth":20,"weekday":null,"startDate":"2026-01-20T00:00:00.000Z","periodRule":"BILL_MONTHS",
          "remindDaysBefore":null,"remindTime":null,"autoPaid":false,"paused":false},
         {"id":"r2","locationId":"loc-oriente","type":"PAYROLL","name":"Nómina","vendor":null,"kind":"PAYROLL","amount":null,
          "freq":"WEEKLY","dayOfMonth":null,"weekday":1,"startDate":"2026-01-05T00:00:00.000Z","periodRule":"DUE_MONTH",
          "autoPaid":false,"paused":false},
         {"id":"r3","locationId":null,"type":"SOFTWARE","name":"POS","vendor":null,"kind":"FIXED","amount":"399",
          "freq":"QUARTERLY","dayOfMonth":5,"weekday":null,"startDate":"2026-01-05T00:00:00.000Z","periodRule":"NEXT_MONTH",
          "autoPaid":true,"paused":false}]
        """
        let rules = try decode([RecurringRule].self, json)
        #expect(rules.map(\.freq) == [.bimonthly, .weekly, .unknown])
        #expect(rules.map(\.periodRule) == [.billMonths, .dueMonth, .unknown])
        #expect(rules[0].dayOfMonth == 20)
        #expect(rules[1].weekday == 1)
        #expect(rules[2].locationId == nil)
        #expect(rules[2].amount == Decimal(399))
        #expect(rules[2].autoPaid)
    }
}

struct StoreDayTests {
    @Test("given a date-only or a UTC-midnight timestamp, should read the same store day; nonsense is nil")
    func parse() {
        #expect(StoreDay("2026-11-23") == StoreDay(year: 2026, month: 11, day: 23))
        #expect(StoreDay("2026-11-23T00:00:00.000Z") == StoreDay(year: 2026, month: 11, day: 23))
        #expect(StoreDay("23/11/2026") == nil)
        #expect(StoreDay("2026-02-30") == nil)
    }

    @Test("should add days across months and years, know its month length, and print YYYY-MM-DD")
    func arithmetic() {
        let d = StoreDay(year: 2026, month: 12, day: 30)
        #expect(d.adding(days: 3) == StoreDay(year: 2027, month: 1, day: 2))
        #expect(d.adding(days: -30) == StoreDay(year: 2026, month: 11, day: 30))
        #expect(StoreDay(year: 2028, month: 2, day: 1).daysInMonth == 29)
        #expect(StoreDay(year: 2026, month: 3, day: 5).string == "2026-03-05")
        #expect(StoreDay(year: 2026, month: 11, day: 30) < StoreDay(year: 2026, month: 12, day: 1))
        #expect(StoreDay(year: 2026, month: 11, day: 20).days(until: StoreDay(year: 2026, month: 11, day: 23)) == 3)
    }

    @Test("given 22:00 on 30 Nov in Mexico City (04:00 UTC 1 Dec), today should be 30 Nov on the store clock")
    func today() {
        let instant = ISO8601DateFormatter().date(from: "2026-12-01T04:00:00Z")!
        #expect(StoreDay.today(now: instant) == StoreDay(year: 2026, month: 11, day: 30))
    }
}
