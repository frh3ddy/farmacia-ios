import Foundation
import Testing
@testable import FarmaciaKit

private let today = StoreDay(year: 2026, month: 11, day: 23)
private let now = ISO8601DateFormatter().date(from: "2026-11-23T16:00:00Z")!   // Mon 10:00 store time

struct DueListTests {
    private func list(_ items: [UpcomingExpense], general: [UpcomingExpense] = [], rules: [RecurringRule], snoozes: Snoozes = Snoozes(),
                      unavailable: Bool = false) -> DueList {
        DueList.make(store: items, general: general, rules: rules, payrollUnavailable: unavailable, snoozes: snoozes, storeName: "Oriente", today: today, now: now)
    }

    @Test("given store and general bills, should list the store's first by date, then the general ones")
    func order() {
        let store = [upcoming("Luz", due: "2026-11-30", amount: "1450", ruleId: "r2"), upcoming("Renta", due: "2026-11-25", amount: "8500", ruleId: "r1")]
        let general = [upcoming("Contador", type: "PROFESSIONAL", due: "2026-11-24", amount: "2500", location: nil, ruleId: "r3")]
        let l = list(store, general: general, rules: [rule("r1"), rule("r2"), rule("r3", location: nil)])
        #expect(l.rows.map(\.name) == ["Renta", "Luz", "Contador"])
        #expect(l.rows.map(\.isGeneral) == [false, false, true])
        #expect(l.header.text == "3 · $12,450.00")
    }

    @Test("given a snoozed bill, should leave it out of the rows and the header total")
    func snoozed() {
        var s = Snoozes()
        s.snooze("r1:2026-11-25", now: now)
        let store = [upcoming("Renta", due: "2026-11-25", amount: "8500", ruleId: "r1"), upcoming("Luz", due: "2026-11-30", amount: "1450", ruleId: "r2")]
        let l = list(store, rules: [rule("r1"), rule("r2")], snoozes: s)
        #expect(l.rows.map(\.name) == ["Luz"])
        #expect(l.header.text == "1 · $1,450.00")
    }

    @Test("given every bill snoozed but rules exist, should say nothing is due, not 'add your fixed expenses'")
    func allSnoozed() {
        var s = Snoozes()
        s.snooze("r1:2026-11-25", now: now)
        let l = list([upcoming("Renta", due: "2026-11-25", amount: "8500", ruleId: "r1")], rules: [rule("r1")], snoozes: s)
        #expect(l.rows.isEmpty)
        #expect(l.header.state == .nothingDue)
    }

    @Test("given no rules at all, should invite adding fixed expenses")
    func noRules() {
        #expect(list([], rules: []).header.state == .addFixedExpenses)
    }

    @Test("given Square down, should mark payroll unavailable and keep it out of the total")
    func squareDown() {
        let l = list([upcoming("Nómina", kind: "PAYROLL", type: "PAYROLL", due: "2026-11-23", amount: nil, ruleId: "rp"),
                      upcoming("Renta", due: "2026-11-25", amount: "8500", ruleId: "r1")],
                     rules: [rule("rp", freq: "WEEKLY", weekday: 1, kind: "PAYROLL"), rule("r1")], unavailable: true)
        #expect(l.header.text == "2 · $8,500.00 + nómina")
        #expect(l.showsSquareNotice)
    }

    @Test("given Square up, should not show the notice")
    func squareUp() {
        #expect(!list([upcoming("Renta", due: "2026-11-25", amount: "8500", ruleId: "r1")], rules: [rule("r1")]).showsSquareNotice)
    }

    @Test("should find a row's snooze key and its occurrence for the pay sheet")
    func lookup() {
        let renta = upcoming("Renta", due: "2026-11-25", amount: "8500", ruleId: "r1")
        let l = list([renta], rules: [rule("r1", name: "Renta")])
        #expect(l.occurrence(id: "r1:2026-11-25")?.name == "Renta")
        #expect(l.rule(for: "r1:2026-11-25")?.id == "r1")
        #expect(l.occurrence(id: "nope") == nil)
    }
}
