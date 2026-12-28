import Foundation
import Testing
@testable import FarmaciaKit

/// Editar gasto: what a saved payment can change, and only that is sent.
@Suite("Editing a saved expense")
struct ExpenseEditDraftTests {
    private let today = StoreDay("2026-12-27")!
    private let luz = expense("e1", type: "UTILITIES", amount: "319.00", date: "2026-12-27T18:00:00.000Z",
                              periodStart: "2026-10-01", periodEnd: "2026-11-30", recurring: "r1", description: "Luz (CFE)")
    private let gas = expense("g1", type: "UTILITIES", amount: "80.5", date: "2026-12-20T18:00:00.000Z")

    private func edit(_ record: ExpenseRecord, role: StaffRole = .owner) throws -> ExpenseEditDraft {
        try #require(ExpenseEditDraft(record, role: role, today: today))
    }
    private func body(_ draft: ExpenseEditDraft) throws -> NSDictionary {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(draft.request)) as? NSDictionary)
    }

    @Test("given nothing changed, there's nothing to save")
    func unchanged() throws {
        let draft = try edit(luz)
        #expect(draft.amountText == "319.00")
        #expect(draft.name == "Luz (CFE)")
        #expect(!draft.canSave)
    }

    @Test("given the months are corrected, should say how it splits and send only the dates")
    func months() throws {
        var draft = try edit(luz)
        #expect(draft.monthsHint == "Cuenta en octubre y noviembre: $159.50 cada mes.")
        draft.from = StoreDay("2026-11-01")!
        draft.to = StoreDay("2026-12-31")!
        #expect(draft.monthsHint == "Cuenta en noviembre y diciembre: $159.50 cada mes.")
        #expect(draft.canSave)
        #expect(try body(draft) == ["periodStart": "2026-11-01", "periodEnd": "2026-12-31"])
    }

    @Test("given the amount changes, the split follows and only the amount goes, as a number")
    func amount() throws {
        var draft = try edit(luz)
        draft.amountText = "$1,320.50"
        #expect(draft.monthsHint == "Cuenta en octubre y noviembre: $660.25 cada mes.")
        #expect(try body(draft) == ["amount": 1320.5])
        for wrong in ["", "0", "12.345", "abc"] {
            draft.amountText = wrong
            #expect(!draft.canSave)
        }
    }

    @Test("given the name changes, should send it trimmed; an empty one can't be saved")
    func name() throws {
        var draft = try edit(luz)
        draft.name = " Luz Oriente "
        #expect(try body(draft) == ["description": "Luz Oriente"])
        draft.name = "  "
        #expect(!draft.canSave)
    }

    @Test("given an expense without a period, its month follows the payment's date")
    func dateMovesMonth() throws {
        var draft = try edit(gas)
        #expect(draft.name == "Servicios")
        draft.date = StoreDay("2026-11-30")!
        #expect(draft.monthsHint == "Cuenta completo en noviembre.")
        #expect(try body(draft) == ["date": "2026-11-30"])
    }

    @Test("given a bill with a period, a new date leaves its months alone, and can't be in the future")
    func dateKeepsMonths() throws {
        var draft = try edit(luz)
        draft.date = StoreDay("2026-12-26")!
        #expect(draft.from == StoreDay("2026-10-01"))
        #expect(try body(draft) == ["date": "2026-12-26"])
        draft.date = StoreDay("2026-12-28")!
        #expect(!draft.canSave)
    }

    @Test("given it's owed, can be marked paid, and its date may be ahead")
    func markPaid() throws {
        let owed = expense("o1", amount: "10", date: "2027-01-05T18:00:00.000Z", paid: false)
        var draft = try edit(owed)
        #expect(!draft.wasPaid)
        draft.name = "Agua"
        #expect(draft.canSave)
        draft.isPaid = true
        #expect(draft.date == today)
        #expect(draft.monthsHint == "Cuenta completo en enero.")
        #expect(try body(draft) == ["description": "Agua", "isPaid": true, "date": "2026-12-27", "periodStart": "2027-01-05", "periodEnd": "2027-01-05"])
    }

    @Test("given it was due later this month, paying it today needs no period; one already due keeps its date")
    func markPaidSameMonth() throws {
        var soon = try edit(expense("o1", amount: "10", date: "2026-12-30T18:00:00.000Z", paid: false))
        soon.isPaid = true
        #expect(soon.canSave)
        #expect(try body(soon) == ["isPaid": true, "date": "2026-12-27"])
        var late = try edit(expense("o1", amount: "10", date: "2026-12-05T18:00:00.000Z", paid: false))
        late.isPaid = true
        #expect(try body(late) == ["isPaid": true])
    }

    @Test("given the date moved and then the months were set back, should send the months the hint says")
    func monthsAfterDate() throws {
        var draft = try edit(gas)
        draft.date = StoreDay("2026-11-30")!
        draft.to = StoreDay("2026-12-20")!
        draft.from = StoreDay("2026-12-20")!
        #expect(draft.monthsHint == "Cuenta completo en diciembre.")
        #expect(try body(draft) == ["date": "2026-11-30", "periodStart": "2026-12-20", "periodEnd": "2026-12-20"])
    }

    @Test("given the dates cross, should say so and not save")
    func crossed() throws {
        var draft = try edit(luz)
        draft.from = StoreDay("2026-12-02")!
        #expect(draft.monthsHint == "El fin del periodo no puede ser antes del inicio.")
        #expect(!draft.canSave)
    }

    @Test("given parts of months, should say each amount")
    func uneven() throws {
        var draft = try edit(luz)
        draft.from = StoreDay("2026-10-17")!
        #expect(draft.monthsHint.hasPrefix("Cuenta en octubre y noviembre: $") && draft.monthsHint.contains(" + $"))
    }

    @Test("only the owner and the accountant can delete, as in the API")
    func whoDeletes() throws {
        #expect(try edit(luz, role: .owner).canDelete && edit(luz, role: .accountant).canDelete)
        #expect(try !edit(luz, role: .manager).canDelete)
    }

    @Test("deleting says what happens to the bill it paid")
    func deleteMessage() throws {
        #expect(try edit(gas).deleteMessage == "No se puede deshacer.")
        #expect(try edit(luz).deleteMessage == "Su recibo quedará sin pagar. Si se cobra solo, puede volver a registrarse. No se puede deshacer.")
    }

    private func pay(_ id: String, _ amount: String, team: String?, paid: Bool = true) -> ExpenseRecord {
        expense(id, type: "PAYROLL", amount: amount, date: "2026-12-21T18:00:00.000Z", periodStart: "2026-12-14", periodEnd: "2026-12-20", paid: paid, team: team)
    }

    @Test("a payroll row opens its payments, one per person by name; other rows open their expense")
    func payrollRow() {
        let records = [pay("p1", "1500", team: "t2"), pay("p2", "900.5", team: "t1", paid: false), pay("p3", "10", team: "gone"), gas]
        let month = ExpenseMonth.make(expenses: records, general: [], upcoming: [], payrollUnavailable: false, month: MonthYear(year: 2026, month: 12),
                                      today: today, storeName: "Oriente", canSeeGeneral: true)
        #expect(month.rows.filter(\.canEdit).map(\.id) == ["g1"])
        let row = month.rows.first { $0.chip == .payroll }
        #expect(row?.payrollIds == ["p1", "p2", "p3"])
        let lines = PayrollPayment.list(records.filter { row!.payrollIds.contains($0.id) }, names: ["t1": "Ana Ruiz", "t2": "Noemi"])
        #expect(lines.map(\.id) == ["p2", "p1", "p3"])
        #expect(lines.map(\.name) == ["Ana Ruiz", "Noemi", "Persona sin nombre en Square"])
        #expect(lines.map(\.detail) == ["Por pagar", "Pagado el 21 dic", "Pagado el 21 dic"])
        #expect(lines.map(\.amountText) == ["$900.50", "$1,500.00", "$10.00"])
    }

    @Test("only the owner and the accountant correct a payroll payment; a manager only marks it paid (Fredy, 2026-12-28)")
    func payrollRoles() throws {
        func opens(_ role: StaffRole) -> Bool { ExpenseEditDraft(pay("p1", "1500", team: "t2"), role: role, today: today) != nil }
        #expect(opens(.owner) && opens(.accountant))
        #expect(!opens(.manager) && !opens(.cashier))
        #expect([StaffRole.owner, .accountant, .manager].map(ExpenseEditDraft.canEditPayroll) == [true, true, false])
        // Their other expenses still open.
        _ = try edit(luz, role: .manager)
    }

    @Test("the month failed to load: the row stays as last seen; loaded without it: its last payment is gone")
    func payrollRowAfterFailure() {
        func month(_ records: [ExpenseRecord]) -> ExpenseMonth {
            ExpenseMonth.make(expenses: records, general: [], upcoming: [], payrollUnavailable: false, month: MonthYear(year: 2026, month: 12),
                              today: today, storeName: "Oriente", canSeeGeneral: true)
        }
        let seen = month([pay("p1", "1500", team: "t2"), gas])
        let id = seen.rows.first { $0.chip == .payroll }!.id
        #expect(ExpenseMonth.payrollRow(id: id, loaded: nil, lastSeen: seen)?.payrollIds == ["p1"])
        #expect(ExpenseMonth.payrollRow(id: id, loaded: month([gas]), lastSeen: seen) == nil)
        // Deleted, and only the reload failed.
        #expect(ExpenseMonth.payrollRow(id: id, loaded: nil, lastSeen: month([gas])) == nil)
    }

    @Test("a payroll payment changes its amount and day, never its person or its week")
    func payrollEdit() throws {
        var draft = try #require(ExpenseEditDraft(pay("p1", "1500", team: "t2"), role: .accountant, today: today, person: "Noemi"))
        #expect(draft.isPayroll)
        #expect(draft.name == "Nómina de Noemi")
        #expect(!draft.canSave)
        draft.amountText = "1450.50"
        draft.date = StoreDay("2026-12-22")!
        #expect(draft.canSave)
        #expect(try body(draft) == ["amount": 1450.5, "date": "2026-12-22"])
        draft.name = "Otra"; draft.from = StoreDay("2026-12-01")!
        #expect(try body(draft) == ["amount": 1450.5, "date": "2026-12-22"])
    }

    @Test("deleting a payroll payment says who and which week stay unpaid")
    func payrollDelete() throws {
        let draft = try #require(ExpenseEditDraft(pay("p1", "1500", team: "t2"), role: .owner, today: today, person: "Noemi"))
        #expect(draft.canDelete)
        #expect(draft.deleteMessage == "Noemi quedará sin su pago del 14 dic al 20 dic en esta sucursal, y se le podrá volver a pagar desde Gastos. No se puede deshacer.")
        #expect(try edit(luz).isPayroll == false)
    }

    @Test("a payroll payment saved without a week moves with its day, and sends no months")
    func payrollLoose() throws {
        let loose = expense("p4", type: "PAYROLL", amount: "10", date: "2026-12-20T18:00:00.000Z")
        var draft = try edit(loose)
        #expect(draft.name == "Nómina")
        draft.date = StoreDay("2026-11-30")!
        #expect(try body(draft) == ["date": "2026-11-30"])
    }

    @Test("a payroll row that's owed can be marked paid: one or several people, only the ones still owed")
    func payrollOwed() {
        func week(_ id: String, _ start: String, _ end: String, paid: Bool) -> ExpenseRecord {
            expense(id, type: "PAYROLL", amount: "10", date: "2026-12-20T18:00:00.000Z", periodStart: start, periodEnd: end, paid: paid)
        }
        let loose = expense("p4", type: "PAYROLL", amount: "10", date: "2026-12-20T18:00:00.000Z", paid: false)
        let month = ExpenseMonth.make(expenses: [week("p1", "2026-12-14", "2026-12-20", paid: true), week("p2", "2026-12-14", "2026-12-20", paid: false),
                                                 week("p3", "2026-12-07", "2026-12-13", paid: true), loose,
                                                 expense("o1", amount: "10", date: "2026-12-20T18:00:00.000Z", paid: false)],
                                      general: [], upcoming: [], payrollUnavailable: false, month: MonthYear(year: 2026, month: 12),
                                      today: today, storeName: "Oriente", canSeeGeneral: true)
        #expect(Set(month.rows.map(\.owedPayrollIds)) == [["p2"], ["p4"], []])
    }
}
