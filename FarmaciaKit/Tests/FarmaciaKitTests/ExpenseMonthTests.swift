import Foundation
import Testing
@testable import FarmaciaKit

// The board's November 2026 for Oriente (docs/design/boards/Gastos.dc.html), today = Monday 23 Nov.

private let today = StoreDay(year: 2026, month: 11, day: 23)
private let nov = MonthYear(year: 2026, month: 11)
private func money(_ s: String) -> Decimal { Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))! }

private func payrollWeek(_ id: String, _ start: String, _ end: String, paidOn: String, amounts: [String], paid: Bool = true) -> [ExpenseRecord] {
    amounts.enumerated().map { i, amount in
        expense("\(id)-\(i)", type: "PAYROLL", amount: amount, date: "\(paidOn)T18:00:00.000Z", periodStart: start, periodEnd: end,
                paid: paid, recurring: "r-nomina", who: "Dolores", description: "Nómina", team: "tm\(i)")
    }
}

private func boardExpenses() -> [ExpenseRecord] {
    payrollWeek("p2", "2026-11-09", "2026-11-15", paidOn: "2026-11-16", amounts: ["1000.10", "1050.00", "1000.00", "1000.00"])
    + [expense("insumos", type: "SUPPLIES", amount: "240", date: "2026-11-12T18:00:00.000Z", who: "Dolores", description: "Insumos", vendor: "Bolsas y etiquetas")]
    + payrollWeek("p1", "2026-11-02", "2026-11-08", paidOn: "2026-11-09", amounts: ["1000.00", "1102.00", "1000.00", "1000.00"])
    + [expense("internet", type: "UTILITIES", amount: "599", date: "2026-11-05T18:00:00.000Z", recurring: "r-inet", description: "Internet (Telmex)"),
       expense("mant", type: "MAINTENANCE", amount: "650", date: "2026-11-03T18:00:00.000Z", paid: false, description: "Mantenimiento", vendor: "Cerrajero"),
       expense("p0", type: "PAYROLL", amount: "4088.49", date: "2026-11-02T18:00:00.000Z", periodStart: "2026-10-26", periodEnd: "2026-11-01",
               recurring: "r-nomina", who: "Dolores", description: "Nómina"),
       expense("renta", type: "RENT", amount: "8500", date: "2026-11-01T18:00:00.000Z", recurring: "r-renta", who: "Fredy", description: "Renta", vendor: "Sr. Jiménez")]
}

private let boardGeneral = [expense("conta", type: "PROFESSIONAL", amount: "2500", date: "2026-11-10T18:00:00.000Z", location: nil, description: "Contador")]

private func boardUpcoming() -> [UpcomingExpense] {
    let week = [person("a", "A", amount: "4004.60")]
    let open = [person("a", "A", amount: "1154.17")]
    return [
        upcoming("Agua", due: "2026-11-20", periodStart: "2026-11-01", periodEnd: "2026-11-30", amount: "320", ruleId: "r-agua"),
        upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22", amount: "4004.60", ruleId: "r-nomina", people: week),
        upcoming("Luz", kind: "VARIES", due: "2026-11-25", periodStart: "2026-09-01", periodEnd: "2026-10-31", amount: "1450", estimate: true, ruleId: "r-luz"),
        upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-30", periodStart: "2026-11-23", periodEnd: "2026-11-29", amount: "1154.17", estimate: true, ruleId: "r-nomina", people: open),
        upcoming("Renta", type: "RENT", due: "2026-12-01", periodStart: "2026-12-01", periodEnd: "2026-12-31", amount: "8500", ruleId: "r-renta"),
        upcoming("Internet", due: "2026-12-05", periodStart: "2026-12-01", periodEnd: "2026-12-31", amount: "599", auto: true, ruleId: "r-inet"),
    ]
}

private func board(general: [ExpenseRecord]? = nil, canSeeGeneral: Bool = true, unavailable: Bool = false, month: MonthYear = nov,
                   expenses: [ExpenseRecord]? = nil, upcoming: [UpcomingExpense]? = nil) -> ExpenseMonth {
    ExpenseMonth.make(expenses: expenses ?? boardExpenses(), general: general ?? boardGeneral, upcoming: upcoming ?? boardUpcoming(),
                      payrollUnavailable: unavailable, month: month, today: today, storeName: "Oriente", canSeeGeneral: canSeeGeneral)
}

struct ExpenseMonthRowsTests {
    @Test("given three payroll expenses of the same store and week, should be one row with 3 personas and the sum")
    func payrollGrouped() throws {
        let m = board(general: [], expenses: payrollWeek("p", "2026-11-09", "2026-11-15", paidOn: "2026-11-16", amounts: ["1000.10", "1050.00", "1000.00"]))
        #expect(m.rows.count == 1)
        let r = try #require(m.rows.first)
        #expect(r.name == "Nómina de Oriente · 9 – 15 nov")
        #expect(r.meta == "3 personas · 16 nov · Dolores")
        #expect(r.amount == money("3050.10"))
        #expect(r.amountText == "$3,050.10")
        #expect(r.isPaid)
        #expect(r.isRecurring)
        #expect(r.chip == .payroll)
    }

    @Test("given a payroll week not fully paid, the group should be 'Por pagar'")
    func payrollPartiallyPaid() throws {
        var week = payrollWeek("p", "2026-11-09", "2026-11-15", paidOn: "2026-11-16", amounts: ["100", "200"])
        week.append(expense("late", type: "PAYROLL", amount: "300", date: "2026-11-16T18:00:00.000Z", periodStart: "2026-11-09", periodEnd: "2026-11-15", paid: false))
        let m = board(general: [], expenses: week)
        #expect(m.rows.count == 1)
        let r = try #require(m.rows.first)
        #expect(r.isPaid == false)
        #expect(r.statusText == "Por pagar")
    }

    @Test("given the same week at two stores' records, only the group per store and period should merge")
    func groupsByPeriod() {
        let a = payrollWeek("a", "2026-11-02", "2026-11-08", paidOn: "2026-11-09", amounts: ["10"])
        let b = payrollWeek("b", "2026-11-09", "2026-11-15", paidOn: "2026-11-16", amounts: ["20"])
        #expect(board(general: [], expenses: a + b).rows.map(\.name) == ["Nómina de Oriente · 9 – 15 nov", "Nómina de Oriente · 2 – 8 nov"])
    }

    @Test("given a payroll week across months, the row should show its share and 'aquí cuenta 1 de sus 7 días'")
    func partialPayroll() throws {
        let m = board(general: [], expenses: [boardExpenses().first { $0.id == "p0" }!])
        let r = try #require(m.rows.first)
        #expect(r.name == "Nómina de Oriente · 26 oct – 1 nov")
        #expect(r.amount == money("584.07"))
        #expect(r.meta == "De $4,088.49 · 2 nov · Dolores · aquí cuenta 1 de sus 7 días")
    }

    @Test("given a bill across three months paid in November, the row should show 'aquí cuenta 1 de sus 3 meses'")
    func partialBill() throws {
        let luz = expense("luz", type: "UTILITIES", amount: "1450", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-09-14", periodEnd: "2026-11-13",
                          recurring: "r-luz", who: "Fredy", description: "Luz (CFE)")
        let r = try #require(board(general: [], expenses: [luz]).rows.first)
        #expect(r.name == "Luz (CFE) · recibo 14 sep – 13 nov")
        #expect(r.meta == "De $1,450.00 · 23 nov · Fredy · aquí cuenta 1 de sus 3 meses")
        // Weighted by the part of each month covered (17, 31 and 13 days): $410.83 + $725.00 + $314.17.
        #expect(r.amount == money("314.17"))
    }

    @Test("given the board's rows, should read vendor, date and who like the board, newest first")
    func plainRows() {
        let m = board(general: [])
        let byName = Dictionary(uniqueKeysWithValues: m.rows.map { ($0.name, $0) })
        #expect(byName["Renta"]?.meta == "Sr. Jiménez · 1 nov · Fredy")
        #expect(byName["Insumos"]?.meta == "Bolsas y etiquetas · 12 nov · Dolores")
        #expect(byName["Internet (Telmex)"]?.meta == "5 nov")
        #expect(byName["Mantenimiento"]?.meta == "Cerrajero · 3 nov · por pagar")
        #expect(byName["Mantenimiento"]?.statusText == "Por pagar")
        #expect(byName["Renta"]?.statusText == "Pagado")
        #expect(byName["Internet (Telmex)"]?.isRecurring == true)
        #expect(byName["Insumos"]?.isRecurring == false)
        #expect(m.rows.first?.name == "Nómina de Oriente · 9 – 15 nov")
        #expect(m.rows.last?.name == "Renta")
    }

    @Test("given a general expense, should be a general row with 'Del negocio · no cuenta en Oriente · 10 nov'")
    func generalRow() {
        let r = board().rows.first { $0.isGeneral }
        #expect(r?.name == "Contador · general")
        #expect(r?.meta == "Del negocio · no cuenta en Oriente · 10 nov")
        #expect(r?.amountText == "$2,500.00")
        #expect(r?.icon == "GE")
    }

    @Test("should make two-letter icons from the name")
    func icons() {
        #expect(ExpenseFormat.initials("Nómina de Oriente") == "NÓ")
        #expect(ExpenseFormat.initials("internet") == "IN")
        #expect(ExpenseFormat.initials("") == "")
    }

    @Test("given a manager who can't see general rows, should have none even if some are passed")
    func managerNoGeneral() {
        let m = board(canSeeGeneral: false)
        #expect(m.rows.contains { $0.isGeneral } == false)
        #expect(m.generalSentence == nil)
    }
}

struct ExpenseMonthChipsTests {
    @Test("given the board's November, chips should count 8, 3, 1, 1, 3 and filter the rows")
    func chips() {
        let m = board()
        #expect(m.chips.map(\.label) == ["Todos", "Nómina", "Renta", "Servicios", "Otros"])
        #expect(m.chips.map(\.count) == [8, 3, 1, 1, 3])
        #expect(m.rows(for: .all).count == 8)
        #expect(m.rows(for: .utilities).map(\.name) == ["Internet (Telmex)"])
        #expect(m.rows(for: .other).count == 3)
    }

    @Test("given a month with nothing, should say there are no expenses yet; given only a chip with nothing, should say it's that kind")
    func empty() {
        let none = board(general: [], expenses: [])
        #expect(none.emptyText == "Aún no hay gastos en noviembre de 2026.")
        #expect(board().emptyText == "No hay gastos de este tipo en noviembre de 2026.")
    }
}

struct ExpenseMonthTotalsTests {
    @Test("given the board's November, the paid total should be the sum of the shown paid store rows, in Decimal")
    func paid() {
        let m = board()
        let shown = m.rows.filter { $0.isPaid && !$0.isGeneral && !$0.isAhead }.reduce(Decimal(0)) { $0 + $1.amount }
        #expect(m.paidTotal == shown)
        #expect(m.paidTotal == money("18075.17"))
        #expect(m.paidText == "$18,075.17")
        #expect(m.paidCountText == "6 gastos")
    }

    @Test("given the board's November, 'Falta pagar' should follow the P&L: unpaid expenses plus occurrences overlapping the month")
    func owed() {
        let m = board()
        // 650 unpaid + 320 agua + 4,004.60 closed week + 1,154.17 week in progress (luz is Sep-Oct, renta and internet are December).
        #expect(m.owedTotal == money("6128.77"))
        #expect(m.owedText == "~$6,128.77")
        #expect(m.owedCountText == "4 gastos de noviembre")
    }

    @Test("given only exact amounts, 'Falta pagar' should have no tilde, and one item reads '1 gasto'")
    func owedExact() {
        let only = [upcoming("Agua", due: "2026-11-20", periodStart: "2026-11-01", periodEnd: "2026-11-30", amount: "320")]
        let m = board(expenses: [], upcoming: only)
        #expect(m.owedText == "$320.00")
        #expect(m.owedCountText == "1 gasto de noviembre")
    }

    @Test("given a payroll week across months unpaid, only its November days should count")
    func owedShare() {
        let week = [upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-12-07", periodStart: "2026-11-30", periodEnd: "2026-12-06", amount: "700",
                             people: [person("a", "A", amount: "700")])]
        #expect(board(expenses: [], upcoming: week).owedTotal == 100)
    }

    @Test("given Square down with payroll overlapping the month, should say 'nómina sin monto' and leave it out of the sum")
    func owedSquareDown() {
        let down = [upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22", amount: nil, estimate: true),
                    upcoming("Agua", due: "2026-11-20", periodStart: "2026-11-01", periodEnd: "2026-11-30", amount: "320")]
        let m = board(unavailable: true, expenses: [], upcoming: down)
        #expect(m.owedTotal == 320)
        #expect(m.owedCountText == "2 gastos · nómina sin monto")
    }

    @Test("given a general occurrence due, it should not count in the store's 'Falta pagar'")
    func owedIgnoresGeneral() {
        let g = [upcoming("Contador", type: "PROFESSIONAL", due: "2026-11-24", periodStart: "2026-11-01", periodEnd: "2026-11-30", amount: "2500", location: nil)]
        #expect(board(expenses: [], upcoming: g).owedTotal == 0)
    }

    @Test("given a general expense, the paid total should leave it out")
    func paidIgnoresGeneral() {
        #expect(board(general: boardGeneral, expenses: []).paidTotal == 0)
    }
}

struct ExpenseMonthSentenceTests {
    @Test("given general expenses, should say 'Aparte: … (no cuentan en lo que deja Oriente)' and where to see them")
    func general() {
        let m = board()
        #expect(m.generalSentence == "Aparte: $2,500.00 en gastos generales del negocio (no cuentan en lo que deja Oriente). Se ven en Reportes › Resultados.")
        #expect(m.showsReportsLink)
    }

    @Test("given rent paid in November for December, should be out of November's totals and in the sentence")
    func paidAhead() throws {
        let ahead = expense("dec", type: "RENT", amount: "8500", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-12-01", periodEnd: "2026-12-31",
                            recurring: "r-renta", who: "Fredy", description: "Renta", vendor: "Sr. Jiménez")
        let m = board(general: [], expenses: [ahead])
        #expect(m.paidTotal == 0)
        #expect(m.paidCountText == "0 gastos")
        #expect(m.generalSentence == "Pagado por adelantado: $8,500.00 que cuentan en diciembre. Se ven en Reportes › Resultados.")
        let r = try #require(m.rows.first)
        #expect(r.isAhead)
        #expect(r.meta == "Sr. Jiménez · 23 nov · Fredy · cuenta en diciembre")
        #expect(r.amountText == "$8,500.00")
    }

    @Test("given a December expense paid in December, should not show in November at all")
    func decemberOnly() {
        let dec = expense("d", type: "RENT", amount: "8500", date: "2026-12-02T18:00:00.000Z", periodStart: "2026-12-01", periodEnd: "2026-12-31")
        #expect(board(general: [], expenses: [dec]).rows.isEmpty)
    }

    @Test("given a manager with an advance payment, should say it but not point to Reportes")
    func managerAhead() {
        let ahead = expense("dec", type: "RENT", amount: "8500", date: "2026-11-23T18:00:00.000Z", periodStart: "2026-12-01", periodEnd: "2026-12-31")
        let m = board(general: [], canSeeGeneral: false, expenses: [ahead])
        #expect(m.generalSentence == "Pagado por adelantado: $8,500.00 que cuentan en diciembre.")
        #expect(m.showsReportsLink == false)
    }

    @Test("given nothing general or ahead, should have no sentence")
    func none() {
        #expect(board(general: []).generalSentence == nil)
    }
}

struct ExpenseMonthNavigationTests {
    @Test("given the current month, next should be disabled; given an earlier month, enabled")
    func next() {
        #expect(board().canGoNext == false)
        #expect(board(month: MonthYear(year: 2026, month: 10)).canGoNext)
    }

    @Test("should title the month in Spanish and step across years")
    func titles() {
        let m = board()
        #expect(m.title == "Noviembre 2026")
        #expect(m.shortName == "noviembre")
        #expect(m.previous == MonthYear(year: 2026, month: 10))
        #expect(m.next == MonthYear(year: 2026, month: 12))
        #expect(board(month: MonthYear(year: 2026, month: 1)).previous == MonthYear(year: 2025, month: 12))
        #expect(board(month: MonthYear(year: 2026, month: 12)).next == MonthYear(year: 2027, month: 1))
    }

    @Test("given Por pagar not here, should show a dash and why; given it is, a real zero", arguments: [
        (ExpenseMonth.Bills.known, "$0.00", "0 gastos de enero"), (.loading, "—", "Cargando…"), (.failed, "—", "No se pudo cargar"),
    ])
    func owedNeedsTheBills(bills: ExpenseMonth.Bills, text: String, caption: String) {
        let month = ExpenseMonth.make(expenses: [], general: [], upcoming: [], payrollUnavailable: false, bills: bills,
                                      month: MonthYear(year: 2027, month: 1), today: StoreDay(year: 2026, month: 12, day: 28),
                                      storeName: "Oriente", canSeeGeneral: false)
        #expect(month.owedText == text)
        #expect(month.owedCountText == caption)
    }
}
