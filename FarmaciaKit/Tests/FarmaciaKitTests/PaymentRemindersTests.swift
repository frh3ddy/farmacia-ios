import Foundation
import Testing
@testable import FarmaciaKit

@Suite("PaymentReminders: what the phone says, and when")
struct PaymentRemindersTests {
    /// 9:00 in Mexico City is 15:00 UTC.
    func at(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    var now: Date { at("2026-11-20T18:00:00Z") } // viernes 20, noon

    func plan(_ items: [UpcomingExpense], snoozes: Snoozes = Snoozes(), amounts: Bool = false, now: Date? = nil) -> [PaymentReminder] {
        PaymentReminders.plan(items, snoozes: snoozes, storeNames: ["loc-oriente": "Oriente"], showsAmounts: amounts, now: now ?? self.now)
    }

    @Test("given a bill 3 days before, should say when it's due at 9:00, and once more the day after")
    func bill() {
        let all = plan([upcoming("Renta", due: "2026-11-30", amount: "8500", vendor: "Inmobiliaria", remindDays: 3)], amounts: true)
        #expect(all.map(\.fireDate) == [at("2026-11-27T15:00:00Z"), at("2026-12-01T15:00:00Z")])
        #expect(all.map(\.title) == ["Renta vence el lunes 30 de noviembre", "Renta venció ayer"])
        #expect(all[0].body == "$8,500.00 · Inmobiliaria · Oriente. Toca para registrar el pago.")
        #expect(Set(all.map(\.id)).count == 2)
    }

    @Test("given amounts off, should leave them out; an estimate carries ~")
    func amounts() {
        let luz = upcoming("Luz", kind: "VARIES", due: "2026-11-25", amount: "1450", estimate: true, remindDays: 0)
        #expect(plan([luz])[0].body == "Oriente. Toca para registrar el pago.")
        #expect(plan([luz], amounts: true)[0].body == "~$1,450.00 · Oriente. Toca para registrar el pago.")
        #expect(plan([luz])[0].title == "Luz vence hoy")
    }

    @Test("given a bill of no store, should say it's the business's")
    func general() {
        #expect(plan([upcoming("Contador", due: "2026-11-25", amount: "900", location: nil, remindDays: 0)])[0].body
            == "General del negocio. Toca para registrar el pago.")
    }

    @Test("given a passed reminder, should only keep what's ahead; Sin aviso says nothing")
    func past() {
        let agua = upcoming("Agua", due: "2026-11-20", amount: "320", remindDays: 0)
        #expect(plan([agua]).map(\.title) == ["Agua venció ayer"])
        #expect(plan([agua], now: at("2026-11-23T18:00:00Z")).isEmpty)
        #expect(plan([upcoming("Gas", due: "2026-11-28", amount: "1")]).isEmpty)
    }

    @Test("given payroll, should say the week and people, never the money")
    func payroll() {
        let people = [person("a", "Ana", amount: "900"), person("b", "Beto", amount: "800")]
        let nomina = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
                              amount: "1700", people: people, remindDays: 0)
        let all = plan([nomina], amounts: true)
        #expect(all.map(\.title) == ["Hoy toca pagar la nómina", "Falta pagar la nómina de ayer"])
        #expect(all[0].body == "Semana del 16 al 22 · 2 personas · Oriente. Toca para revisar y pagar.")
        let paid = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
                            amount: "0", people: [], remindDays: 0)
        #expect(plan([paid], now: at("2026-11-23T06:30:00Z")).isEmpty)
        #expect(plan([paid]).count == 2) // the week isn't over: the shifts are still coming
    }

    @Test("given a domiciliado, should say it was charged, on the day, and never that it's overdue")
    func autoPaid() {
        let all = plan([upcoming("Internet", due: "2026-11-24", amount: "399", auto: true, remindDays: 3)], amounts: true)
        #expect(all.map(\.title) == ["Internet: se cobra hoy"])
        #expect(all[0].fireDate == at("2026-11-24T15:00:00Z"))
        #expect(all[0].body == "$399.00 · Oriente. No tienes que registrarlo.")
    }

    @Test("given a snoozed bill, should keep that reminder and not send two at the same time")
    func snoozed() {
        var snoozes = Snoozes()
        let agua = upcoming("Agua", due: "2026-11-20", amount: "320", remindDays: 0)
        snoozes.snooze(agua.id, now: now)
        let all = plan([agua], snoozes: snoozes)
        #expect(all.map(\.title) == ["Por pagar"])
        #expect(all[0].body == "Agua · Oriente. Toca para registrar el pago.")
        #expect(all[0].fireDate == at("2026-11-21T15:00:00Z"))
    }

    @Test("given more than iOS keeps, should schedule the nearest")
    func limit() {
        let items = (1...28).flatMap { day in
            (1...3).map { upcoming("G\($0)", due: String(format: "2026-12-%02d", day), amount: "1", ruleId: "r\($0)", remindDays: 0) }
        }
        let all = plan(items.reversed())
        #expect(all.count == PaymentReminders.limit)
        #expect(all.first?.fireDate == at("2026-12-01T15:00:00Z"))
        #expect(all.map(\.fireDate) == all.map(\.fireDate).sorted())
    }

    @Test("given a role, should read what it may see", arguments: [
        (StaffRole.owner, [["days": "60"]]),
        (.accountant, [["locationId": "s1", "days": "60"], ["scope": "general", "days": "60"]]),
        (.manager, [["locationId": "s1", "days": "60"]]),
        (.cashier, []),
    ])
    func queries(role: StaffRole, expected: [[String: String]]) {
        #expect(PaymentReminders.queries(role: role, storeId: "s1") == expected)
    }

    @Test("given the recurrente editor's preview, should read as the reminder will")
    func preview() {
        var draft = RecurringDraft(storeId: "loc-oriente", storeName: "Oriente", today: StoreDay("2026-11-20")!, storeHasPayroll: false)
        draft.name = "Internet"
        draft.amountText = "399"
        #expect(draft.pushBody(people: nil, showsAmounts: false) == "Oriente. Toca para registrar el pago.")
        #expect(draft.pushBody(people: nil, showsAmounts: true) == "$399.00 · Oriente. Toca para registrar el pago.")
        draft.autoPaid = true
        #expect(draft.pushTitle == "Internet: se cobra hoy")
        #expect(draft.pushBody(people: nil, showsAmounts: false) == "Oriente. No tienes que registrarlo.")
    }

    @Test("given a paid bill, should know every reminder it may have", arguments: [0, 1, 3, 7])
    func ids(days: Int) {
        var snoozes = Snoozes()
        let agua = upcoming("Agua", due: "2026-12-10", amount: "320", remindDays: days)
        snoozes.snooze(agua.id, now: now)
        let all = plan([agua], snoozes: snoozes)
        #expect(all.count == 3)
        #expect(Set(all.map(\.id)).isSubset(of: PaymentReminders.ids(of: agua.id)))
    }

    @Test("given a wage saved as a fixed bill, should not write its amount")
    func fixedWage() {
        let now = ISO8601DateFormatter().date(from: "2026-11-20T15:00:00Z")!
        let plan = PaymentReminders.plan([upcoming("Sueldo", type: "PAYROLL", due: "2026-11-24", amount: "2500", remindDays: 0)],
                                         snoozes: Snoozes(), storeNames: [:], showsAmounts: true, now: now)
        #expect(!plan.isEmpty && plan.allSatisfy { !$0.body.contains("2,500") })
    }
}
