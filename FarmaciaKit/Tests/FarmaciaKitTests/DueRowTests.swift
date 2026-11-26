import Foundation
import Testing
@testable import FarmaciaKit

// The board's Por pagar list (docs/design/boards/Gastos.dc.html), today = Monday 23 Nov 2026.

private let today = StoreDay(year: 2026, month: 11, day: 23)
private func row(_ u: UpcomingExpense, _ r: RecurringRule?, unavailable: Bool = false) -> DueRow {
    DueRow.make(u, rule: r, storeName: "Oriente", today: today, unavailable: unavailable)
}

struct StoreDayTextTests {
    @Test("should print short dates, weekdays and ranges in Spanish whatever the phone's language")
    func text() {
        #expect(StoreDay(year: 2026, month: 11, day: 20).shortText == "20 nov")
        #expect(StoreDay(year: 2026, month: 11, day: 25).weekdayText == "miércoles")
        #expect(StoreDay(year: 2026, month: 12, day: 1).longText == "martes 1 dic")
        #expect(StoreDay(year: 2026, month: 11, day: 16).rangeText(to: StoreDay(year: 2026, month: 11, day: 22)) == "16 – 22 nov")
        #expect(StoreDay(year: 2026, month: 11, day: 30).rangeText(to: StoreDay(year: 2026, month: 12, day: 6)) == "30 nov – 6 dic")
    }

    @Test("should format money and hours like the board")
    func format() {
        #expect(ExpenseFormat.money(Decimal(string: "8500")!) == "$8,500.00")
        #expect(ExpenseFormat.money(Decimal(string: "1154.17")!) == "$1,154.17")
        #expect(ExpenseFormat.hours(minutes: 2101) == "35:01 h")
        #expect(ExpenseFormat.hours(minutes: 0) == "0:00 h")
    }
}

struct DueRowWhenTests {
    @Test("given agua due 20 nov, should be 'Venció hace 3 días · 20 nov' in critical, with Pagar")
    func overdue() {
        let r = row(upcoming("Agua", due: "2026-11-20", amount: "320"), rule(day: 20))
        #expect(r.whenText == "Venció hace 3 días · 20 nov")
        #expect(r.whenTone == .critical)
        #expect(r.action == .pay)
        #expect(r.amountText == "$320.00")
        #expect(r.meta == "Mensual · día 20")
    }

    @Test("given a bill 1 day overdue, should say 'hace 1 día', not 'días'")
    func overdueOne() {
        #expect(row(upcoming("Agua", due: "2026-11-22", amount: "320"), nil).whenText == "Venció hace 1 día · 22 nov")
    }

    @Test("given due today, should be 'Vence hoy' in caution")
    func dueToday() {
        let r = row(upcoming("Agua", due: "2026-11-23", amount: "320"), nil)
        #expect(r.whenText == "Vence hoy")
        #expect(r.whenTone == .caution)
    }

    @Test("given due tomorrow, should be 'Vence mañana' with the weekday date, in caution")
    func tomorrow() {
        let r = row(upcoming("Agua", due: "2026-11-24", amount: "320"), nil)
        #expect(r.whenText == "Vence mañana · martes 24 nov")
        #expect(r.whenTone == .caution)
    }

    @Test("given 2 and 3 days out, should be caution with the weekday; 8 days neutral with the weekday; 12 days neutral without")
    func ahead() {
        let two = row(upcoming("Luz", due: "2026-11-25", amount: "1450"), nil)
        #expect(two.whenText == "Vence en 2 días · miércoles 25 nov")
        #expect(two.whenTone == .caution)
        #expect(row(upcoming("Luz", due: "2026-11-26", amount: "1"), nil).whenTone == .caution)
        let eight = row(upcoming("Renta", due: "2026-12-01", amount: "8500"), nil)
        #expect(eight.whenText == "Vence en 8 días · martes 1 dic")
        #expect(eight.whenTone == .neutral)
        let twelve = row(upcoming("Internet", due: "2026-12-05", amount: "599"), nil)
        #expect(twelve.whenText == "Vence en 12 días · 5 dic")
    }

    @Test("given 9 days out, should still print the weekday; 10 days should not")
    func weekdayEdge() {
        #expect(row(upcoming("A", due: "2026-12-02", amount: "1"), nil).whenText == "Vence en 9 días · miércoles 2 dic")
        #expect(row(upcoming("A", due: "2026-12-03", amount: "1"), nil).whenText == "Vence en 10 días · 3 dic")
    }
}

struct DueRowActionTests {
    @Test("given internet autoPaid due 5 dic, should be 'Se cobra el 5 dic' with no Pagar, meta 'domiciliado'")
    func auto() {
        let r = row(upcoming("Internet (Telmex)", due: "2026-12-05", amount: "599", auto: true), rule(day: 5))
        #expect(r.whenText == "Se cobra el 5 dic")
        #expect(r.action == .auto)
        #expect(r.meta == "Mensual · día 5 · domiciliado")
    }

    @Test("given an autoPaid bill tomorrow, should say 'Se cobra el martes 24 nov'")
    func autoTomorrow() {
        #expect(row(upcoming("Internet", due: "2026-11-24", amount: "599", auto: true), nil).whenText == "Se cobra el martes 24 nov")
    }

    @Test("given an autoPaid bill 7 days overdue, the server still books it, so no Pagar")
    func autoSevenDays() {
        let r = row(upcoming("Internet", due: "2026-11-16", amount: "599", auto: true), nil)
        #expect(r.action == .auto)
        #expect(r.whenText == "Venció hace 7 días · 16 nov")
    }

    @Test("given an autoPaid bill 8 days overdue, should get Pagar and 'no se cobró solo'")
    func autoEightDays() {
        let r = row(upcoming("Internet", due: "2026-11-15", amount: "599", auto: true), rule(day: 15))
        #expect(r.action == .pay)
        #expect(r.meta == "Mensual · día 15 · domiciliado · no se cobró solo")
        #expect(r.whenText == "Venció hace 8 días · 15 nov")
    }
}

struct DueRowAmountTests {
    @Test("given VARIES with an estimate, should show '~$1,450.00' and say where it comes from")
    func varies() {
        let r = row(
            upcoming("Luz (CFE)", kind: "VARIES", due: "2026-11-25", periodStart: "2026-09-01", periodEnd: "2026-10-31", amount: "1450", estimate: true),
            rule(freq: "BIMONTHLY", day: 25, kind: "VARIES", periodRule: "BILL_MONTHS"))
        #expect(r.amountText == "~$1,450.00")
        #expect(r.amountIsMuted == false)
        #expect(r.meta == "Cada 2 meses · día 25 · recibo de sep – oct · estimado de los últimos 3 recibos")
        #expect(r.action == .pay)
    }

    @Test("given VARIES with amount nil, should say 'Sin estimado' muted, with no estimate note, and still allow Pagar")
    func variesNoEstimate() {
        let r = row(upcoming("Luz", kind: "VARIES", due: "2026-11-25", amount: nil, estimate: true), rule(freq: "MONTHLY", day: 25, kind: "VARIES"))
        #expect(r.amountText == "Sin estimado")
        #expect(r.amountIsMuted)
        #expect(r.meta == "Mensual · día 25")
        #expect(r.action == .pay)
    }

    @Test("given a vendor, should end the meta with it")
    func vendor() {
        let r = row(upcoming("Renta", type: "RENT", due: "2026-12-01", amount: "8500", vendor: "Sr. Jiménez"), rule(day: 1))
        #expect(r.meta == "Mensual · día 1 · Sr. Jiménez")
        #expect(r.amountText == "$8,500.00")
    }

    @Test("given a general bill, should say 'Del negocio' and be marked general")
    func general() {
        let r = row(upcoming("Contador", type: "PROFESSIONAL", due: "2026-12-10", amount: "2500", location: nil), rule(day: 10, location: nil))
        #expect(r.isGeneral)
        #expect(r.meta == "Mensual · día 10 · Del negocio")
    }

    @Test("given each frequency, should phrase it like the board")
    func frequencies() {
        func meta(_ r: RecurringRule) -> String { row(upcoming("X", due: "2026-12-10", amount: "1"), r).meta }
        #expect(meta(rule(freq: "WEEKLY", weekday: 1)) == "Semanal · lunes")
        #expect(meta(rule(freq: "BIWEEKLY", weekday: 5)) == "Cada 2 semanas · viernes")
        #expect(meta(rule(freq: "BIMONTHLY", day: 20)) == "Cada 2 meses · día 20")
        #expect(meta(rule(freq: "YEARLY", day: 15)) == "Anual · día 15")
        #expect(meta(rule(freq: "QUARTERLY", day: 15)) == "")
    }

    @Test("given no rule (not loaded), should still build the row from the occurrence")
    func noRule() {
        let r = row(upcoming("Renta", due: "2026-12-01", amount: "8500", vendor: "Sr. Jiménez"), nil)
        #expect(r.meta == "Sr. Jiménez")
        #expect(r.name == "Renta")
    }
}

struct DueRowPayrollTests {
    private let crew = [
        person("t1", "Jaquelín Perez", minutes: 2101, amount: "875.43", rate: "25"),
        person("t2", "Maribel Santamaria", minutes: 2530, amount: "1054.17"),
        person("t3", "Maria Dolores Santamaria", mode: "FIXED", amount: "1000.00"),
        person("t4", "Nohemi Chico", minutes: 2580, amount: "1075.00"),
    ]

    @Test("given a closed week, should list a sub-line per person, name the store and week, and allow Pagar")
    func closedWeek() {
        let u = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
                         amount: "4004.60", people: crew)
        let r = row(u, rule(freq: "WEEKLY", weekday: 1, kind: "PAYROLL"))
        #expect(r.name == "Nómina de Oriente · 16 – 22 nov")
        #expect(r.whenText == "Vence hoy")
        #expect(r.amountText == "$4,004.60")
        #expect(r.meta == "Semanal · lunes · 4 personas")
        #expect(r.action == .pay)
        #expect(r.subLines.map(\.text) == ["Jaquelín · 35:01 h", "Maribel · 42:10 h", "Dolores · fijo", "Nohemi · 43:00 h"])
        #expect(r.subLines.map(\.amountText) == ["$875.43", "$1,054.17", "$1,000.00", "$1,075.00"])
    }

    @Test("given the week in progress (estimate), should be '~$1,154.17', close on Sunday, no Pagar, meta 'estimado'")
    func weekInProgress() {
        let now = [
            person("t2", "Maribel Santamaria", minutes: 190, amount: "79.17"),
            person("t4", "Nohemi Chico", minutes: 180, amount: "75.00"),
            person("t3", "Maria Dolores Santamaria", mode: "FIXED", amount: "1000.00"),
        ]
        let u = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-30", periodStart: "2026-11-23", periodEnd: "2026-11-29",
                         amount: "1154.17", estimate: true, people: now)
        let r = row(u, rule(freq: "WEEKLY", weekday: 1, kind: "PAYROLL"))
        #expect(r.amountText == "~$1,154.17")
        #expect(r.action == .closesSunday)
        #expect(r.meta == "Semanal · lunes · 3 personas · estimado")
        #expect(r.whenText == "Vence en 7 días · lunes 30 nov")
        #expect(r.subLines.count == 3)
    }

    @Test("given Square down, should say 'No disponible' muted, no action, no sub-lines, and why in the meta")
    func squareDown() {
        let u = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
                         amount: nil, estimate: true, people: nil, hasPayments: false)
        let r = row(u, rule(freq: "WEEKLY", weekday: 1, kind: "PAYROLL"), unavailable: true)
        #expect(r.amountText == "No disponible")
        #expect(r.amountIsMuted)
        #expect(r.action == .none)
        #expect(r.subLines.isEmpty)
        #expect(r.meta == "Semanal · lunes · sin las horas de Square")
        #expect(r.note == nil)
    }

    @Test("given Square down and some people already paid, should add the plan's note")
    func squareDownWithPayments() {
        let u = upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22",
                         amount: nil, estimate: true, people: nil, hasPayments: true)
        #expect(row(u, nil, unavailable: true).note == "Ya tiene pagos · se confirma cuando vuelva Square")
    }
}
