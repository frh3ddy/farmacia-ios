import Foundation
import Testing
@testable import FarmaciaKit

// S23 step 3 (D3, D9, D10): the editor's draft, Guardar, and the POST / PUT bodies.

private let nov28 = StoreDay(year: 2026, month: 11, day: 28)

private func savedRule(kind: String = "FIXED", amount: String? = "8500", vendor: String? = "Sr. Jiménez", type: String = "RENT",
                       freq: String = "MONTHLY", day: Int? = 1, weekday: Int? = nil, remind: Int? = 3, autoPaid: Bool = false,
                       paused: Bool = false, location: String? = "loc-oriente") -> RecurringRule {
    let json = """
    {"id":"r1","locationId":\(q(location)),"type":"\(type)","name":"Renta","vendor":\(q(vendor)),"kind":"\(kind)",
     "amount":\(q(amount)),"freq":"\(freq)","dayOfMonth":\(day.map(String.init) ?? "null"),
     "weekday":\(weekday.map(String.init) ?? "null"),"startDate":"2026-01-01","periodRule":"DUE_MONTH",
     "remindDaysBefore":\(remind.map(String.init) ?? "null"),"remindTime":"09:00","autoPaid":\(autoPaid),"paused":\(paused)}
    """
    return try! JSONDecoder().decode(RecurringRule.self, from: Data(json.utf8))
}

private func blank(hasPayroll: Bool = false) -> RecurringDraft {
    RecurringDraft(storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: hasPayroll)
}

struct RecurringDraftTests {
    @Test("given blank, canSave should be false until Nombre, Tipo and Monto")
    func blankCanSave() {
        var d = blank()
        #expect(d.title == "Nuevo recurrente")
        #expect(d.kind == .fixed && d.schedule.freq == .monthly && d.remindDaysBefore == 3)
        #expect(!d.canSave)
        d.name = "Renta del local"
        #expect(!d.canSave)
        d.setType(.rent)
        #expect(!d.canSave)
        d.amountText = "8,500"
        #expect(d.canSave)
        d.isOffline = true
        #expect(!d.canSave)
    }

    @Test("given no session store, a store rule should not save and the body should never carry an empty locationId")
    func noStore() {
        var d = RecurringDraft(storeId: "", storeName: "Sucursal", today: nov28, storeHasPayroll: false)
        d.name = "Contador"
        d.setType(.professional)
        d.amountText = "2500"
        #expect(d.isGeneral)
        #expect(d.canSave)
        if case .null = d.createBody["locationId"] {} else { Issue.record("locationId should be null") }
        d.isGeneral = false
        #expect(!d.canSave)
        #expect(d.saveHint == "Sin sucursal en esta sesión: solo puedes guardarlo como general del negocio.")
    }

    @Test("given the Luz (CFE) template, body should be VARIES, BIMONTHLY, BILL_MONTHS, vendor CFE, store id, no amount")
    func luzTemplate() throws {
        var d = RecurringDraft(template: .luz, storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: false)
        #expect(d.name == "Luz (CFE)")
        #expect(d.amountText.isEmpty)
        #expect(d.canSave)
        let body = d.createBody
        #expect(body["kind"] == .text("VARIES"))
        #expect(body["freq"] == .text("BIMONTHLY"))
        #expect(body["periodRule"] == .text("BILL_MONTHS"))
        #expect(body["type"] == .text("UTILITIES"))
        #expect(body["vendor"] == .text("CFE"))
        #expect(body["locationId"] == .text("loc-oriente"))
        #expect(body["amount"] == nil)
        #expect(body["autoPaid"] == .flag(false))
        d.isGeneral = true
        #expect(d.createBody["locationId"] == .null)
    }

    @Test("given the Renta template with an amount, body should be FIXED with the amount, día 1, reminder 3 at 09:00")
    func rentaTemplate() {
        var d = RecurringDraft(template: .renta, storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: false)
        d.amountText = "8500"
        let body = d.createBody
        #expect(body["amount"] == .money(8500))
        #expect(body["dayOfMonth"] == .int(1))
        #expect(body["startDate"] == .text("2026-12-01"))
        #expect(body["remindDaysBefore"] == .int(3))
        #expect(body["remindTime"] == .text("09:00"))
        #expect(body["vendor"] == nil)
    }

    @Test("given Mensual día 1 switched to Anual on 28 nov, the Próximo pago picker and startDate should agree on 1 dic")
    func monthlyToYearly() {
        var d = RecurringDraft(template: .renta, storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: false)
        d.amountText = "8500"
        d.setFrequency(.yearly)
        let dic1 = StoreDay(year: 2026, month: 12, day: 1)
        #expect(d.schedule.nextPayment == dic1)
        #expect(d.schedule.startDate(today: nov28) == dic1)
        #expect(d.schedule.line == "Anual · 1 dic")
        #expect(d.createBody["startDate"] == .text("2026-12-01"))
    }

    @Test("given an existing Mensual día 5 rule switched to Cada 2 meses, the picker should show 5 dic, the date sent")
    func editMonthlyToBimonthly() {
        var d = RecurringDraft(rule: savedRule(day: 5), estimate: nil, overdue: 0, storeId: "loc-oriente", storeName: "Oriente",
                               today: nov28, storeHasPayroll: false)
        d.setFrequency(.bimonthly)
        #expect(d.schedule.nextPayment == StoreDay(year: 2026, month: 12, day: 5))
        #expect(d.updateBody == ["freq": .text("BIMONTHLY"), "dayOfMonth": .int(5), "startDate": .text("2026-12-05")])
    }

    @Test("given a create that timed out, a new rule with the same name, kind and store should count as saved; an older one shouldn't")
    func createRetryMatch() {
        var d = RecurringDraft(template: .renta, storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: false)
        d.amountText = "8500"
        let old = savedRule()                           // "Renta" at Oriente from before the save
        let made = rule("r9", kind: "FIXED", type: "RENT", name: "Renta", location: "loc-oriente")
        let elsewhere = rule("r10", kind: "FIXED", type: "RENT", name: "Renta", location: "loc-lolita")
        let varies = rule("r11", kind: "VARIES", type: "RENT", name: "Renta", location: "loc-oriente")
        #expect(d.savedMatch(before: [old], after: [old, made])?.id == "r9")
        #expect(d.savedMatch(before: [old], after: [old]) == nil)
        #expect(d.savedMatch(before: [old], after: [old, elsewhere, varies]) == nil)
        d.isGeneral = true
        #expect(d.savedMatch(before: [], after: [made]) == nil)
    }

    @Test("given a store that got a payroll rule since the sheet opened, a new Nómina should be refused before the POST")
    func payrollRecheck() {
        let d = RecurringDraft(template: .nomina, storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: false)
        let payroll = rule("p1", freq: "WEEKLY", weekday: 1, kind: "PAYROLL", type: "PAYROLL", name: "Nómina")
        #expect(d.payrollConflict(in: [payroll]) == "Ya hay una nómina en Oriente")
        #expect(d.payrollConflict(in: [savedRule()]) == nil)
        let bill = RecurringDraft(template: .renta, storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: false)
        #expect(bill.payrollConflict(in: [payroll]) == nil)
    }

    @Test("given an edit of the store's existing payroll rule, the payroll re-check should not refuse it")
    func payrollRecheckEdit() {
        let payroll = rule("p1", freq: "WEEKLY", weekday: 1, kind: "PAYROLL", type: "PAYROLL", name: "Nómina")
        let d = RecurringDraft(rule: payroll, estimate: nil, overdue: 0, storeId: "loc-oriente", storeName: "Oriente",
                               today: nov28, storeHasPayroll: true)
        #expect(d.payrollConflict(in: [payroll]) == nil)
    }

    @Test("given Sin aviso on an edit, PUT body should be remindDaysBefore null only; 7 días antes sends 7 and 09:00")
    func reminderEdit() {
        var d = RecurringDraft(rule: savedRule(), estimate: nil, overdue: 0, storeId: "loc-oriente", storeName: "Oriente",
                               today: nov28, storeHasPayroll: false)
        #expect(d.updateBody.isEmpty)
        d.remindDaysBefore = nil
        #expect(d.updateBody == ["remindDaysBefore": .null])
        d.remindDaysBefore = 7
        #expect(d.updateBody == ["remindDaysBefore": .int(7), "remindTime": .text("09:00")])
    }

    @Test("given an edit that clears the vendor and changes the day, PUT should send vendor null and the new schedule")
    func vendorAndSchedule() {
        var d = RecurringDraft(rule: savedRule(), estimate: nil, overdue: 0, storeId: "loc-oriente", storeName: "Oriente",
                               today: nov28, storeHasPayroll: false)
        d.vendor = "  "
        d.schedule.dayOfMonth = 5
        #expect(d.updateBody == ["vendor": .null, "freq": .text("MONTHLY"), "dayOfMonth": .int(5), "startDate": .text("2026-12-05")])
    }

    @Test("given Siempre igual with Se cobra solo, then Varía, autoPaid should be false (and sent false on the edit)")
    func autoPaidOffForVaries() {
        var d = RecurringDraft(rule: savedRule(autoPaid: true), estimate: nil, overdue: 0, storeId: "loc-oriente",
                               storeName: "Oriente", today: nov28, storeHasPayroll: false)
        #expect(d.autoPaid)
        d.setKind(.varies)
        #expect(!d.autoPaid)
        #expect(d.updateBody == ["kind": .text("VARIES"), "autoPaid": .flag(false)])
    }

    @Test("given a payroll rule, kind and store should be locked; a bill can't become payroll; a second payroll is blocked")
    func payrollLocks() {
        let payroll = RecurringDraft(rule: savedRule(kind: "PAYROLL", amount: nil, vendor: nil, type: "PAYROLL", freq: "WEEKLY",
                                                     day: nil, weekday: 1, remind: 0),
                                     estimate: nil, overdue: 0, storeId: "loc-oriente", storeName: "Oriente", today: nov28,
                                     storeHasPayroll: true)
        #expect(payroll.isPayroll)
        #expect(!payroll.canChangeKind)
        #expect(!payroll.canGeneral)
        #expect(payroll.canSave)

        var bill = RecurringDraft(rule: savedRule(), estimate: nil, overdue: 0, storeId: "loc-oriente", storeName: "Oriente",
                                  today: nov28, storeHasPayroll: false)
        #expect(!bill.canPickPayroll)
        bill.setType(.payroll)
        #expect(bill.kind == .fixed && bill.type == .rent)

        var second = blank(hasPayroll: true)
        #expect(!second.canPickPayroll)
        #expect(second.payrollBlockedText == "Ya hay una nómina en Oriente")
        second.setType(.payroll)
        #expect(second.type == nil)

        var first = blank()
        first.isGeneral = true
        first.setType(.payroll)
        #expect(first.isPayroll && !first.isGeneral && first.schedule.freq == .weekly && first.remindDaysBefore == 0)
        first.name = "Nómina"
        #expect(first.canSave)
        #expect(first.createBody["kind"] == .text("PAYROLL"))
        #expect(first.createBody["weekday"] == .int(1))
    }

    @Test("given Varía with an estimate, the Monto row should be read only '~$1,450.00'; with none, 'Sin estimado…'")
    func variesEstimate() {
        let luz = RecurringDraft(rule: savedRule(kind: "VARIES", amount: nil, vendor: "CFE"), estimate: 1450, overdue: 0,
                                 storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: false)
        #expect(luz.estimateLabel == "Estimado · de los últimos 3 recibos")
        #expect(luz.estimateText == "~$1,450.00")
        let gas = RecurringDraft(rule: savedRule(kind: "VARIES", amount: nil, vendor: nil), estimate: nil, overdue: 0,
                                 storeId: "loc-oriente", storeName: "Oriente", today: nov28, storeHasPayroll: false)
        #expect(gas.estimateLabel == "Sin estimado: se calcula con los primeros pagos")
        #expect(gas.estimateText == "—")
    }

    @Test("given Semanal, Al mes anterior isn't offered and falls back to Al mes en que vence")
    func weeklyPeriods() {
        var d = blank()
        d.periodRule = .previousMonth
        #expect(d.periodOptions.map(\.label) == ["Al mes en que vence", "Al mes anterior", "A los meses del recibo"])
        d.schedule.freq = .weekly
        #expect(d.periodOptions.map(\.label) == ["Al mes en que vence", "A los días desde el pago anterior"])
        #expect(d.effectivePeriodRule == .dueMonth)
    }

    @Test("given a paused rule, the editor should offer Reanudar and its body paused false")
    func pause() {
        let d = RecurringDraft(rule: savedRule(paused: true), estimate: nil, overdue: 0, storeId: "loc-oriente",
                               storeName: "Oriente", today: nov28, storeHasPayroll: false)
        #expect(d.pauseLabel == "Reanudar")
        #expect(d.pauseBody == ["paused": .flag(false)])
        #expect(d.pauseToast == "Reanudado: vuelve a aparecer en Por pagar.")
        #expect(d.nextLine == "En pausa: sin próximo pago hasta que lo reanudes")
    }
}
