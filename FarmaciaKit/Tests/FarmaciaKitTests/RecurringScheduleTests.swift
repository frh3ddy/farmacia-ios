import Foundation
import Testing
@testable import FarmaciaKit

// S23 step 2 (D1, D2): the editor's "Se repite" fields, the startDate sent, the rule line and "Próximo".

private let nov28 = StoreDay(year: 2026, month: 11, day: 28) // sábado

private func ruleJSON(freq: String, day: Int? = nil, weekday: Int? = nil, start: String, remind: Int? = 3) -> RecurringRule {
    let json = """
    {"id":"r1","locationId":"loc-oriente","type":"UTILITIES","name":"Agua","vendor":null,"kind":"FIXED","amount":"320",
     "freq":"\(freq)","dayOfMonth":\(day.map(String.init) ?? "null"),"weekday":\(weekday.map(String.init) ?? "null"),
     "startDate":"\(start)","periodRule":"DUE_MONTH","remindDaysBefore":\(remind.map(String.init) ?? "null"),
     "remindTime":"09:00","autoPaid":false,"paused":false}
    """
    return try! JSONDecoder().decode(RecurringRule.self, from: Data(json.utf8))
}

struct RecurringScheduleTests {
    @Test("given Mensual día 1 on 28 nov, startDate should be 2026-12-01, line 'Mensual · día 1', next 'martes 1 de diciembre'")
    func monthly() {
        var s = RecurringSchedule.new(today: nov28)
        s.dayOfMonth = 1
        #expect(s.startDate(today: nov28) == StoreDay(year: 2026, month: 12, day: 1))
        #expect(s.line == "Mensual · día 1")
        #expect(s.nextLong(today: nov28) == "martes 1 de diciembre")
        #expect(s.fields(today: nov28) == ["freq": .text("MONTHLY"), "dayOfMonth": .int(1), "startDate": .text("2026-12-01")])
    }

    @Test("given a new rule, should be Mensual on today's day, due today ('hoy, ...'); 29–31 shows the short-month hint")
    func blankAndHint() {
        var s = RecurringSchedule.new(today: nov28)
        #expect(s.freq == .monthly)
        #expect(s.dayOfMonth == 28)
        #expect(s.nextLong(today: nov28) == "hoy, sábado 28 de noviembre")
        #expect(!s.showsShortMonthHint)
        s.dayOfMonth = 31
        #expect(s.showsShortMonthHint)
        #expect(s.startDate(today: nov28) == StoreDay(year: 2026, month: 11, day: 30))
    }

    @Test("given Quincenal lunes with Primer pago 7 dic, body freq BIWEEKLY, weekday 1, startDate 2026-12-07")
    func biweekly() {
        var s = RecurringSchedule.new(today: nov28)
        s.freq = .biweekly
        s.firstPayment = StoreDay(year: 2026, month: 12, day: 7)
        #expect(s.fields(today: nov28) == ["freq": .text("BIWEEKLY"), "weekday": .int(1), "startDate": .text("2026-12-07")])
        #expect(s.line == "Quincenal · cada lunes")
        #expect(s.nextLong(today: nov28) == "lunes 7 de diciembre")
    }

    @Test("given Semanal, the default payday should be lunes, the next one on or after today")
    func weekly() {
        var s = RecurringSchedule.new(today: nov28)
        s.freq = .weekly
        #expect(s.line == "Semanal · cada lunes")
        #expect(s.startDate(today: nov28) == StoreDay(year: 2026, month: 11, day: 30))
        #expect(s.fields(today: nov28)["weekday"] == .int(1))
    }

    @Test("given Anual Próximo pago 25 mar, body dayOfMonth 25, startDate 2027-03-25, line 'Anual · 25 mar'")
    func yearly() {
        var s = RecurringSchedule.new(today: nov28)
        s.freq = .yearly
        s.setNextPayment(StoreDay(year: 2027, month: 3, day: 25))
        #expect(s.fields(today: nov28) == ["freq": .text("YEARLY"), "dayOfMonth": .int(25), "startDate": .text("2027-03-25")])
        #expect(s.line == "Anual · 25 mar")
    }

    @Test("given an existing Cada 2 meses rule from 25 ene, should read Próximo pago 25 ene 2027 and not count as a change")
    func fromRule() {
        let rule = ruleJSON(freq: "BIMONTHLY", day: 25, start: "2026-01-25")
        let s = RecurringSchedule(rule: rule, today: nov28)
        #expect(s.nextPayment == StoreDay(year: 2027, month: 1, day: 25))
        #expect(s.line == "Cada 2 meses · día 25")
        #expect(!s.changed(from: rule, today: nov28))
    }

    @Test("given an edit from día 1 to día 5 with 1 overdue occurrence, the warning should say 'Tiene 1 pago vencido…'")
    func overdueWarning() {
        let rule = ruleJSON(freq: "MONTHLY", day: 1, start: "2026-01-01")
        var s = RecurringSchedule(rule: rule, today: nov28)
        #expect(s.warning(from: rule, overdue: 1, today: nov28) == nil)
        s.dayOfMonth = 5
        #expect(s.changed(from: rule, today: nov28))
        #expect(s.warning(from: rule, overdue: 1, today: nov28)
                == "Tiene 1 pago vencido en Por pagar. Al cambiar el día deja de aparecer: págalo antes si ya se pagó.")
        #expect(s.warning(from: rule, overdue: 2, today: nov28)
                == "Tiene 2 pagos vencidos en Por pagar. Al cambiar el día dejan de aparecer: págalos antes si ya se pagaron.")
        #expect(s.warning(from: rule, overdue: 0, today: nov28) == nil)
    }

    @Test("given an existing Quincenal rule, should keep its 14-day phase and not count as a change")
    func biweeklyFromRule() {
        let rule = ruleJSON(freq: "BIWEEKLY", weekday: 1, start: "2026-11-23")
        let s = RecurringSchedule(rule: rule, today: nov28)
        #expect(s.firstPayment == StoreDay(year: 2026, month: 12, day: 7))
        #expect(!s.changed(from: rule, today: nov28))
    }
}
