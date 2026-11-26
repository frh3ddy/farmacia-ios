import Foundation
import Testing
@testable import FarmaciaKit

// The board's six Por pagar items (today = Monday 23 Nov 2026) and the header over them.

private let today = StoreDay(year: 2026, month: 11, day: 23)
private func row(_ u: UpcomingExpense, unavailable: Bool = false) -> DueRow {
    DueRow.make(u, rule: nil, storeName: "Oriente", today: today, unavailable: unavailable)
}

private func boardRows() -> [DueRow] {
    let closed = [person("a", "A", amount: "875.43"), person("b", "B", amount: "1054.17"), person("c", "C", mode: "FIXED", amount: "1000.00"),
                  person("d", "D", amount: "1075.00")]
    let open = [person("b", "B", amount: "79.17"), person("d", "D", amount: "75.00"), person("c", "C", mode: "FIXED", amount: "1000.00")]
    return [
        row(upcoming("Agua", due: "2026-11-20", amount: "320")),
        row(upcoming("Nómina", kind: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22", amount: "4004.60", people: closed)),
        row(upcoming("Luz", kind: "VARIES", due: "2026-11-25", amount: "1450", estimate: true)),
        row(upcoming("Nómina", kind: "PAYROLL", due: "2026-11-30", periodStart: "2026-11-23", periodEnd: "2026-11-29", amount: "1154.17", estimate: true, people: open)),
        row(upcoming("Renta", due: "2026-12-01", amount: "8500")),
        row(upcoming("Internet", due: "2026-12-05", amount: "599", auto: true)),
    ]
}

struct DueHeaderTests {
    @Test("given the board's six items, should be '6 · $16,027.77', the sum of the amounts shown, estimates included")
    func board() {
        let header = DueHeader.make(rows: boardRows(), hasRules: true)
        #expect(header.count == 6)
        #expect(header.total == Decimal(string: "16027.77"))
        #expect(header.text == "6 · $16,027.77")
        #expect(header.state == .rows)
    }

    @Test("given Square down, payroll should stay out of the total and the text should end '+ nómina'")
    func squareDown() {
        let down = row(upcoming("Nómina", kind: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22", amount: nil, estimate: true),
                       unavailable: true)
        let agua = row(upcoming("Agua", due: "2026-11-20", amount: "320"))
        let header = DueHeader.make(rows: [agua, down], hasRules: true)
        #expect(header.count == 2)
        #expect(header.total == 320)
        #expect(header.text == "2 · $320.00 + nómina")
    }

    @Test("given a bill with no estimate, should count it but add nothing")
    func noEstimate() {
        let luz = row(upcoming("Luz", kind: "VARIES", due: "2026-11-25", amount: nil, estimate: true))
        let header = DueHeader.make(rows: [luz], hasRules: true)
        #expect(header.text == "1 · $0.00")
    }

    @Test("given no recurring rules at all, should offer to add fixed expenses; given rules but nothing due, say nothing is due")
    func empty() {
        let none = DueHeader.make(rows: [], hasRules: false)
        #expect(none.state == .addFixedExpenses)
        #expect(none.text == nil)
        let clear = DueHeader.make(rows: [], hasRules: true)
        #expect(clear.state == .nothingDue)
        #expect(clear.text == nil)
    }

    @Test("given a single payroll row only while Square is down, should still read '1 · $0.00 + nómina'")
    func onlyPayroll() {
        let down = row(upcoming("Nómina", kind: "PAYROLL", due: "2026-11-23", periodStart: "2026-11-16", periodEnd: "2026-11-22", amount: nil), unavailable: true)
        #expect(DueHeader.make(rows: [down], hasRules: true).text == "1 · $0.00 + nómina")
    }
}

struct DueOrderTests {
    @Test("given general and store bills, should list the store's first by due date, then the general ones by due date (D8)")
    func order() {
        let generalSoon = row(upcoming("Contador", type: "PROFESSIONAL", due: "2026-11-24", amount: "2500", location: nil))
        let storeLate = row(upcoming("Renta", due: "2026-12-01", amount: "8500"))
        let storeEarly = row(upcoming("Agua", due: "2026-11-20", amount: "320"))
        let generalLate = row(upcoming("Software", type: "SOFTWARE", due: "2026-12-10", amount: "399", location: nil))
        let ordered = DueHeader.ordered([generalLate, storeLate, generalSoon, storeEarly])
        #expect(ordered.map(\.name) == ["Agua", "Renta", "Contador", "Software"])
    }

    @Test("given the same due date, should keep the order the API sent")
    func stable() {
        let a = row(upcoming("A", due: "2026-11-24", amount: "1", ruleId: "ra"))
        let b = row(upcoming("B", due: "2026-11-24", amount: "1", ruleId: "rb"))
        #expect(DueHeader.ordered([b, a]).map(\.name) == ["B", "A"])
    }
}
