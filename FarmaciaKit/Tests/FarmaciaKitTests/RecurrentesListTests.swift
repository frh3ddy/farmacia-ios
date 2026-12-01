import Foundation
import Testing
@testable import FarmaciaKit

// S23 step 4 (D4–D6, D8): the Recurrentes list, its order and "≈ al mes".

private let nov30 = StoreDay(year: 2026, month: 11, day: 30) // lunes

private func savedRule(_ id: String, _ name: String, kind: String = "FIXED", amount: String? = nil, freq: String = "MONTHLY",
                       day: Int? = nil, weekday: Int? = nil, start: String = "2026-01-01", vendor: String? = nil,
                       remind: Int? = 3, autoPaid: Bool = false, paused: Bool = false, location: String? = "loc-oriente") -> RecurringRule {
    let json = """
    {"id":"\(id)","locationId":\(q(location)),"type":"\(kind == "PAYROLL" ? "PAYROLL" : "UTILITIES")","name":"\(name)",
     "vendor":\(q(vendor)),"kind":"\(kind)","amount":\(q(amount)),"freq":"\(freq)","dayOfMonth":\(day.map(String.init) ?? "null"),
     "weekday":\(weekday.map(String.init) ?? "null"),"startDate":"\(start)","periodRule":"DUE_MONTH",
     "remindDaysBefore":\(remind.map(String.init) ?? "null"),"remindTime":"09:00","autoPaid":\(autoPaid),"paused":\(paused)}
    """
    return try! JSONDecoder().decode(RecurringRule.self, from: Data(json.utf8))
}

struct RecurrentesListTests {
    @Test("given Agua overdue 20 nov and Renta next 1 dic, Agua should come first with 'Próximo: venció 20 nov'")
    func overdueFirst() {
        let rules = [savedRule("renta", "Renta", amount: "8500", day: 1, vendor: "Sr. Jiménez"),
                     savedRule("agua", "Agua", amount: "320", day: 20, vendor: "SOAPAP", remind: 1)]
        let due = [upcoming("Renta", due: "2026-12-01", amount: "8500", ruleId: "renta"),
                   upcoming("Agua", due: "2026-11-20", amount: "320", ruleId: "agua"),
                   upcoming("Agua", due: "2026-12-20", amount: "320", ruleId: "agua")]
        let list = RecurrentesList.make(rules: rules, general: [], upcoming: due, role: .owner, today: nov30)
        #expect(list.active.rows.map(\.id) == ["agua", "renta"])
        let agua = list.active.rows[0]
        #expect(agua.nextText == "Próximo: venció 20 nov")
        #expect(agua.initials == "AG")
        #expect(agua.rule == "Mensual · día 20 · SOAPAP")
        #expect(agua.remind == "Aviso 1 día antes")
        #expect(agua.amountText == "$320.00")
        #expect(agua.isEditable)
        #expect(list.active.rows[1].nextText == "Próximo: 1 dic")
        // The editor's D2 warning counts the rule's overdue dates.
        #expect(RecurrentesList.overdue(rules[1], upcoming: due, today: nov30) == 1)
        #expect(RecurrentesList.overdue(rules[0], upcoming: due, today: nov30) == 0)
    }

    @Test("given a paused rule, it should be last with 'En pausa: no aparece en Por pagar' and no Próximo")
    func pausedLast() {
        let rules = [savedRule("gas", "Gas", kind: "VARIES", day: 10, vendor: "Gas Uribe", paused: true),
                     savedRule("renta", "Renta", amount: "8500", day: 1)]
        let list = RecurrentesList.make(rules: rules, general: [], upcoming: [], role: .owner, today: nov30)
        #expect(list.active.rows.map(\.id) == ["renta", "gas"])
        let gas = list.active.rows[1]
        #expect(gas.name == "Gas · en pausa")
        #expect(gas.remind == "En pausa: no aparece en Por pagar")
        #expect(gas.nextText == nil)
        #expect(gas.amountText == "Varía")
        #expect(list.active.monthlyText == "≈ $8,500.00 al mes")
    }

    @Test("given the payroll occurrence due today with payroll: [], Próximo should be the next Monday")
    func payrollPaidToday() {
        let rules = [savedRule("nom", "Nómina", kind: "PAYROLL", freq: "WEEKLY", weekday: 1, start: "2026-01-05", remind: 0)]
        let due = [upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-30", amount: "0", ruleId: "nom", people: [])]
        let list = RecurrentesList.make(rules: rules, general: [], upcoming: due, role: .owner, today: nov30,
                                        crew: "5 personas (4 por horas, 1 sueldo fijo)")
        let row = list.active.rows[0]
        #expect(row.nextText == "Próximo: 7 dic")
        #expect(row.amountText == "De Square")
        #expect(row.initials == "NÓ")
        #expect(row.rule == "Semanal · cada lunes · 5 personas (4 por horas, 1 sueldo fijo)")
        #expect(row.remind == "Aviso el mismo día")
    }

    @Test("given payroll paid today (payroll: []) and next week's ~$4,004.60, ≈ al mes should use next week's amount")
    func payrollMonthly() {
        let rules = [savedRule("nom", "Nómina", kind: "PAYROLL", freq: "WEEKLY", weekday: 1, start: "2026-01-05", remind: 0)]
        let due = [upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-30", amount: "0", ruleId: "nom", people: []),
                   upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-12-07", amount: "4004.60", estimate: true,
                            ruleId: "nom", people: [person("jaq", "Jaquelín", amount: "4004.60")])]
        let list = RecurrentesList.make(rules: rules, general: [], upcoming: due, role: .owner, today: nov30)
        #expect(list.active.monthlyText == "≈ $17,353.27 al mes")
    }

    @Test("given Renta $8,500 Mensual, Internet $599 Mensual and a Quincenal $1,000, '≈ $11,265.67 al mes'")
    func monthly() {
        let rules = [savedRule("renta", "Renta", amount: "8500", day: 1),
                     savedRule("inet", "Internet (Telmex)", amount: "599", day: 5, vendor: "Telmex", autoPaid: true),
                     savedRule("q", "Limpieza", amount: "1000", freq: "BIWEEKLY", weekday: 1, start: "2026-11-23")]
        let list = RecurrentesList.make(rules: rules, general: [], upcoming: [], role: .owner, today: nov30)
        #expect(list.active.monthlyText == "≈ $11,265.67 al mes")
        let inet = list.active.rows.first { $0.id == "inet" }
        #expect(inet?.initials == "IN")
        #expect(inet?.rule == "Mensual · día 5 · domiciliado · Telmex")
        #expect(inet?.remind == "Aviso cuando se cobre")
        #expect(list.active.rows.first { $0.id == "q" }?.nextText == "Próximo: 7 dic")
    }

    @Test("given Varía with an estimate in /upcoming, the amount should be '~$1,450.00' and count in the month")
    func variesEstimate() {
        let rules = [savedRule("luz", "Luz (CFE)", kind: "VARIES", freq: "BIMONTHLY", day: 25, start: "2026-01-25", vendor: "CFE")]
        let due = [upcoming("Luz (CFE)", kind: "VARIES", due: "2027-01-25", amount: "1450", estimate: true, ruleId: "luz")]
        let list = RecurrentesList.make(rules: rules, general: [], upcoming: due, role: .owner, today: nov30)
        #expect(list.active.rows[0].initials == "CFE")
        #expect(list.active.rows[0].amountText == "~$1,450.00")
        #expect(list.active.rows[0].rule == "Cada 2 meses · día 25 · CFE")
        #expect(list.active.monthlyText == "≈ $725.00 al mes")
    }

    @Test("given role encargado, rows shouldn't be editable, the payroll line shouldn't count people, no general section")
    func manager() {
        let rules = [savedRule("nom", "Nómina", kind: "PAYROLL", freq: "WEEKLY", weekday: 1, start: "2026-01-05")]
        let general = [savedRule("cont", "Contador", amount: "2500", day: 5, location: nil)]
        let list = RecurrentesList.make(rules: rules, general: general, upcoming: [], role: .manager, today: nov30,
                                        crew: "5 personas (4 por horas, 1 sueldo fijo)")
        #expect(!list.active.rows[0].isEditable)
        #expect(list.active.rows[0].rule == "Semanal · cada lunes")
        #expect(list.general == nil)
    }

    @Test("given owner with a general rule, a 'Generales del negocio' section with its own ≈ al mes; none when empty")
    func generalSection() {
        let general = [savedRule("cont", "Contador", amount: "2500", day: 5, vendor: "Despacho Ruiz", location: nil)]
        let list = RecurrentesList.make(rules: [], general: general, upcoming: [], role: .accountant, today: nov30)
        #expect(list.general?.rows.map(\.id) == ["cont"])
        #expect(list.general?.monthlyText == "≈ $2,500.00 al mes")
        #expect(list.active.rows.isEmpty)
        #expect(list.active.monthlyText == nil)
        #expect(!list.isEmpty)
        #expect(RecurrentesList.make(rules: [], general: [], upcoming: [], role: .owner, today: nov30).general == nil)
        #expect(RecurrentesList.make(rules: [], general: [], upcoming: [], role: .owner, today: nov30).isEmpty)
    }
}
