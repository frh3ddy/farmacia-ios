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

    @Test("given nothing unpaid, there's no note")
    func none() throws {
        #expect(try unpaid([]).note(storeName: "Oriente", monthName: "mayo") == nil)
    }

    @Test("the month line names the month and today")
    func monthLine() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Mexico_City"))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 21)))
        let month = MonthSoFar(day, calendar: calendar)
        #expect(month.name == "noviembre")
        #expect(month.intro == "Noviembre va al lunes 23. Los números cambian con cada venta.")
        #expect(month.through == "Noviembre, al lunes 23")
    }
}
