import Foundation
import Testing
@testable import FarmaciaKit

/// GET /inventory/reports/profit-loss: every section's rows must add up to its total.
@Suite("The profit and loss statement")
struct ProfitLossStatementTests {
    private func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private func sum(_ lines: [StatementLine]) -> Decimal {
        lines.reduce(0) { $0 + ($1.adds ? 1 : -1) * (StoreMonthResult.decimal($1.amount) ?? 0) }
    }

    private func expenses(general: String = "", shrinkage: String = #""shrinkage":"300","shrinkageLosses":"500","shrinkageRecovered":"200""#,
                          total: String) throws -> PLOperatingExpenses {
        try decode(#"{"byType":[{"type":"RENT","amount":"8000","percentage":"80"},{"type":"WATER","amount":"2000.50","percentage":"20"}]\#(general),\#(shrinkage),"total":"\#(total)"}"#)
    }

    @Test("given the whole business, store rows + general rows + merma should be the total")
    func wholeBusiness() throws {
        let general = #","general":{"byType":[{"type":"SOFTWARE","amount":"5000","percentage":"100"}],"total":"5000"}"#
        let report = try expenses(general: general, total: "15300.50")
        #expect(report.generalLines.map(\.type) == ["SOFTWARE"])
        #expect(sum(report.lines) + sum(report.generalLines) == Decimal(string: "-15300.5"))
    }

    @Test("given one store, the server sends no general expenses")
    func oneStore() throws {
        let report = try expenses(total: "10300.50")
        #expect(report.generalLines.isEmpty)
        #expect(sum(report.lines) == Decimal(string: "-10300.5"))
    }

    @Test("merma: losses and what was recovered apart; an older server's net figure in one row, even with a recovery")
    func merma() throws {
        #expect(try expenses(total: "0").lines.suffix(2) == [
            .init(label: "Merma", amount: "500", adds: false), .init(label: "Mercancía recuperada", amount: "200", adds: true),
        ])
        #expect(try expenses(shrinkage: #""shrinkage":"500","shrinkageLosses":"500","shrinkageRecovered":"0""#, total: "0").lines.last
            == .init(label: "Merma", amount: "500", adds: false))
        #expect(try expenses(shrinkage: #""shrinkage":"-300","shrinkageRecovered":"500""#, total: "0").lines.last
            == .init(label: "Merma", amount: "-300", adds: false))
    }

    @Test("given returns and Yastás, the income rows should be the total")
    func income() throws {
        let revenue: PLRevenue = try decode(#"{"sales":"100000","returns":"1500","netSales":"98500","yastasServiceRevenue":"3000","total":"101500"}"#)
        #expect(revenue.lines.map(\.label) == ["Total de Ventas", "Devoluciones", "Comisiones Yastás"])
        #expect(sum(revenue.lines) == 101_500)
    }

    @Test("given units that came back, the cost rows should be the total")
    func cost() throws {
        let cost: PLCostOfGoodsSold = try decode(#"{"productCosts":"60000","returns":"900","total":"59100"}"#)
        #expect(cost.lines.map(\.label) == ["Costos de Productos", "Costo de lo devuelto"])
        #expect(sum(cost.lines) == -59_100)
    }

    @Test("given no returns or Yastás, or an older server, should show one row", arguments: [#""returns":"0","yastasServiceRevenue":"0.00","#, ""])
    func onlySales(extra: String) throws {
        let revenue: PLRevenue = try decode(#"{"sales":"100",\#(extra)"total":"100"}"#)
        #expect(revenue.lines == [.init(label: "Total de Ventas", amount: "100", adds: true)])
    }
}
