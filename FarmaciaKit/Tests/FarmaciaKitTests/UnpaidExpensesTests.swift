import Foundation
import Testing
@testable import FarmaciaKit

/// The note under "Lo que deja {sucursal}", from GET /expenses/pending.
@Suite("What the store still has to pay this month")
struct UnpaidExpensesTests {
    private func unpaid(_ items: [(String, String?, Bool)], payrollUnavailable: Bool = false) throws -> UnpaidExpenses {
        let rows = items.map { name, amount, estimate in
            #"{"id":"x","name":"\#(name)","amount":\#(amount.map { "\"\($0)\"" } ?? "null"),"amountIsEstimate":\#(estimate)}"#
        }.joined(separator: ",")
        return try JSONDecoder().decode(UnpaidExpenses.self, from: Data(#"{"total":"0","count":0,"items":[\#(rows)],"payrollUnavailable":\#(payrollUnavailable)}"#.utf8))
    }

    @Test("given exact and estimated amounts, should name each and say how much the result drops")
    func board() throws {
        let note = try unpaid([("Agua", "320", false), ("Nómina", "4004.60", false), ("Nómina", "1297.03", true)])
            .note(storeName: "Oriente", monthName: "noviembre")
        #expect(note == "Faltan por pagar gastos de noviembre: Nómina ~$5,302 y Agua $320. Lo que deja Oriente va a bajar unos $5,622.")
    }

    @Test("given an expense without an amount, the drop is at least that")
    func noAmount() throws {
        #expect(try unpaid([("Agua", "320", false), ("Basura", nil, false)]).note(storeName: "Lolita", monthName: "noviembre")
            == "Faltan por pagar gastos de noviembre: Agua $320 y Basura (sin monto). Lo que deja Lolita va a bajar unos $320 o más.")
    }

    @Test("given only expenses without an amount, should not say a figure")
    func nothingKnown() throws {
        #expect(try unpaid([("Basura", nil, false)]).note(storeName: "Lolita", monthName: "noviembre")
            == "Faltan por pagar gastos de noviembre: Basura (sin monto). Lo que deja Lolita va a bajar.")
    }

    @Test("given many, should name the three largest and count the rest")
    func many() throws {
        let note = try unpaid([("A", "1", false), ("B", "50", false), ("C", "40", false), ("D", "30", false), ("E", "2", false)])
            .note(storeName: "Oriente", monthName: "mayo")
        #expect(note == "Faltan por pagar gastos de mayo: B $50, C $40, D $30 y 2 más. Lo que deja Oriente va a bajar unos $123.")
    }

    @Test("given Square is down, payroll comes without an amount and is still named")
    func payrollWithoutAmount() throws {
        #expect(try unpaid([("Nómina", nil, true)], payrollUnavailable: true).note(storeName: "Oriente", monthName: "mayo")
            == "Faltan por pagar gastos de mayo: Nómina (sin monto). Lo que deja Oriente va a bajar.")
        // A store without payroll owes none, whatever Square says.
        #expect(try unpaid([], payrollUnavailable: true).note(storeName: "Oriente", monthName: "mayo") == nil)
    }

    private func bill(_ name: String, _ amount: String?, due: String) -> String {
        #"{"name":"\#(name)","amount":\#(amount.map { "\"\($0)\"" } ?? "null"),"amountIsEstimate":true,"dueDate":"\#(due)"}"#
    }
    private func note(_ bills: String...) throws -> String? {
        try JSONDecoder().decode(UnpaidExpenses.self, from: Data(#"{"items":[\#(bills.joined(separator: ","))]}"#.utf8))
            .note(storeName: "Oriente", monthName: "diciembre", today: StoreDay("2026-12-27")!)
    }

    @Test("given a bill due after this month, should say when, not that it's missing")
    func dueLater() throws {
        #expect(try note(bill("Luz (CFE)", "138.92", due: "2027-02-27"))
            == "Diciembre lleva ~$139 de Luz (CFE), que vence el 27 feb. Aún no se resta de lo que deja Oriente.")
        #expect(try note(bill("Luz (CFE)", nil, due: "2027-02-27"))
            == "Diciembre lleva una parte de Luz (CFE) (sin monto), que vence el 27 feb. Aún no se resta de lo que deja Oriente.")
    }

    @Test("given several due later, should name them with the total")
    func manyLater() throws {
        #expect(try note(bill("Luz (CFE)", "138.92", due: "2027-02-27"), bill("Agua", "300", due: "2027-01-05"))
            == "Diciembre lleva unos $439 de gastos que vencen después: Agua ~$300 y Luz (CFE) ~$139. Aún no se restan de lo que deja Oriente.")
    }

    @Test("given one of them without an amount, the total is at least that")
    func laterFloor() throws {
        #expect(try note(bill("Luz (CFE)", "138.92", due: "2027-02-27"), bill("Agua", nil, due: "2027-01-05"))
            == "Diciembre lleva unos $139 o más de gastos que vencen después: Luz (CFE) ~$139 y Agua (sin monto). Aún no se restan de lo que deja Oriente.")
    }

    @Test("given both, should say what's missing first, with only its amount")
    func both() throws {
        #expect(try note(bill("Luz (CFE)", "138.92", due: "2027-02-27"), bill("Agua", "300", due: "2026-12-31"))
            == "Faltan por pagar gastos de diciembre: Agua ~$300. Lo que deja Oriente va a bajar unos $300. "
            + "Diciembre lleva ~$139 de Luz (CFE), que vence el 27 feb. Aún no se resta de lo que deja Oriente.")
    }

    @Test("given nothing unpaid, there's no note")
    func none() throws {
        #expect(try unpaid([]).note(storeName: "Oriente", monthName: "mayo") == nil)
    }
}
