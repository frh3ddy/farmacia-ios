import Foundation
import Testing
@testable import FarmaciaKit

private let today = StoreDay(year: 2026, month: 11, day: 23)

private func repeating(_ freq: RecurringFrequency, day: Int? = nil) -> ExpenseDraft {
    var d = ExpenseDraft(role: .owner, storeName: "Oriente", today: today, clientRequestId: "req-1")
    d.storeId = "loc-oriente"
    d.type = .utilities
    d.amountText = "850"
    d.what = "Luz"
    d.vendor = "CFE"
    d.repeats = true
    d.repeatFreq = freq
    d.repeatDay = day
    return d
}

private func object(_ value: some Encodable) throws -> [String: Any] {
    try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
}

struct RepeatPlanTests {
    @Test("given Mensual day 23 paid on 23 nov, should plan rule + pay '<id>:2026-11-23', next 23 dic")
    func monthlyOnDueDate() throws {
        let d = repeating(.monthly, day: 23)
        let plan = try #require(d.repeatPlan)
        #expect(plan.steps == [.createRule, .payOccurrence(StoreDay(year: 2026, month: 11, day: 23))])
        #expect(plan.occurrenceId(ruleId: "r9") == "r9:2026-11-23")
        #expect(d.nextText == "23 dic")
    }

    @Test("given Mensual day 1 paid on 23 nov, should plan rule + expense, next 1 dic")
    func monthlyOffDueDate() throws {
        let d = repeating(.monthly, day: 1)
        #expect(try #require(d.repeatPlan).steps == [.createRule, .createExpense])
        #expect(d.nextText == "1 dic")
    }

    @Test("given no day chosen, should default to the date's day")
    func defaultDay() throws {
        let d = repeating(.monthly)
        let body = try object(try #require(d.ruleRequest))
        #expect(body["dayOfMonth"] as? Int == 23)
        #expect(body["weekday"] == nil)
    }

    @Test("given Quincenal from lunes 23 nov, should send BIWEEKLY weekday 1 and next 'lunes 7 dic'")
    func biweekly() throws {
        let d = repeating(.biweekly)
        let body = try object(try #require(d.ruleRequest))
        #expect(body["freq"] as? String == "BIWEEKLY")
        #expect(body["weekday"] as? Int == 1)
        #expect(body["dayOfMonth"] == nil)
        #expect(d.nextText == "lunes 7 dic")
        #expect(try #require(d.repeatPlan).steps == [.createRule, .payOccurrence(today)])
    }

    @Test("given por pagar vence 30 nov, should plan the rule only with startDate 2026-11-30")
    func owed() throws {
        var d = repeating(.monthly)
        d.isPaid = false
        d.dueDate = StoreDay(year: 2026, month: 11, day: 30)
        #expect(try #require(d.repeatPlan).steps == [.createRule])
        let body = try object(try #require(d.ruleRequest))
        #expect(body["startDate"] as? String == "2026-11-30")
        #expect(body["dayOfMonth"] as? Int == 30)
        #expect(d.nextText == "30 nov")
    }

    @Test("given the rule body, should be FIXED with name, vendor, amount number, DUE_MONTH, remind 3 days at 09:00")
    func ruleBody() throws {
        let body = try object(try #require(repeating(.monthly, day: 23).ruleRequest))
        #expect(body["name"] as? String == "Luz")
        #expect(body["type"] as? String == "UTILITIES")
        #expect(body["kind"] as? String == "FIXED")
        #expect(body["amount"] as? Double == 850)
        #expect(body["vendor"] as? String == "CFE")
        #expect(body["periodRule"] as? String == "DUE_MONTH")
        #expect(body["remindDaysBefore"] as? Int == 3)
        #expect(body["remindTime"] as? String == "09:00")
        #expect(body["startDate"] as? String == "2026-11-23")
        // POST /expenses/recurring makes a rule with no locationId general (unlike POST /expenses): send the store.
        #expect(body["locationId"] as? String == "loc-oriente")
    }

    @Test("given no session store, Se repite should only be offered for a general expense, never with an empty locationId")
    func noStoreRepeat() throws {
        var d = repeating(.monthly, day: 23)
        d.storeId = ""
        #expect(!d.canRepeat)
        #expect(d.ruleRequest == nil)
        d.isGeneral = true
        #expect(d.canRepeat)
        #expect(try object(try #require(d.ruleRequest))["locationId"] is NSNull)
    }

    @Test("given no 'Qué fue', should name the rule with the type label; general sends locationId null; Sin aviso sends null reminder")
    func nameGeneralNoReminder() throws {
        var d = repeating(.monthly, day: 23)
        d.what = ""
        d.isGeneral = true
        d.remindDaysBefore = nil
        let body = try object(try #require(d.ruleRequest))
        #expect(body["name"] as? String == "Luz, agua, internet")
        #expect(body["locationId"] is NSNull)
        #expect(body["remindDaysBefore"] is NSNull)
        #expect(body["remindTime"] == nil)
    }

    @Test("given repeat off, payroll or a manager, should have no plan")
    func noPlan() {
        var d = repeating(.monthly, day: 23)
        d.repeats = false
        #expect(d.repeatPlan == nil && d.ruleRequest == nil)
        d = repeating(.monthly, day: 23)
        d.type = .payroll
        #expect(d.repeatPlan == nil)
        var m = ExpenseDraft(role: .manager, storeName: "Oriente", today: today, clientRequestId: "x")
        m.type = .rent; m.amountText = "5"; m.repeats = true
        #expect(m.repeatPlan == nil)
    }

    @Test("given offline, should have no plan (Se repite needs a connection)")
    func offline() {
        var d = repeating(.monthly, day: 23)
        d.isOffline = true
        #expect(d.repeatPlan == nil)
    }

    @Test("given the occurrence payment, should carry the amount, date, reference and the period")
    func payBody() throws {
        var d = repeating(.monthly, day: 23)
        d.reference = "F-1"
        let pay = try #require(d.payOccurrenceRequest)
        #expect(pay.date == "2026-11-23")
        #expect(pay.amount == 850)
        #expect(pay.reference == "F-1")
        #expect(pay.clientRequestId == "req-1")
    }
}
