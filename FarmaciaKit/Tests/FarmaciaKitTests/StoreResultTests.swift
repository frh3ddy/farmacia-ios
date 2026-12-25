import Foundation
import Testing
@testable import FarmaciaKit

/// Board Resultados: a store's lines, from its sales down to what it leaves.
@Suite("A store's result")
struct StoreResultTests {
    static func result(sales: Decimal = 186_400, returns: Decimal = 1_200, cost: Decimal = 120_380, yastas: Decimal = 1_850,
                       merma: Decimal = 1_320, expenses: [(String, Decimal)]? = [("RENT", 8_500), ("PAYROLL", 10_225)]) -> StoreResult {
        StoreResult(sales: sales, returns: returns, cost: cost, yastas: yastas, merma: merma,
                    expenses: expenses?.map { .init(type: $0.0, amount: $0.1) })
    }

    private func line(_ kind: StoreResult.Kind, of result: StoreResult) -> StoreResult.Line? {
        result.lines(seesMermaDetail: true).first { $0.kind == kind }
    }

    @Test("the lines go from sales to what it leaves, and the figures add up")
    func lines() {
        let lines = Self.result().lines(seesMermaDetail: true)
        #expect(lines.map(\.kind) == [.sales, .cost, .gross, .yastas, .merma, .expense("RENT"), .expense("PAYROLL"), .leaves])
        #expect(lines.map(\.amount) == ["$185,200", "−$120,380", "$64,820", "+$1,850", "−$1,320", "−$8,500", "−$10,225", "$46,625"])
        #expect(lines.map(\.percent) == [nil, "65%", "35%", nil, "1%", "5%", "6%", "25%"])
        #expect(lines.first?.note == "Ventas $186,400 − devoluciones $1,200")
        #expect(lines.last?.note == "De cada $100 que vende, le quedan $25.")
        #expect(lines.last?.tone == .positive)
    }

    @Test("given no returns, Ventas has nothing to explain")
    func noReturns() {
        #expect(line(.sales, of: Self.result(returns: 0))?.note == nil)
    }

    @Test("given no Yastás, there's no line for it")
    func noYastas() {
        #expect(line(.yastas, of: Self.result(yastas: 0)) == nil)
    }

    @Test("given a loss, red, and it says how much it loses")
    func loss() {
        let last = line(.leaves, of: Self.result(expenses: [("RENT", 83_870)]))
        #expect(last?.amount == "−$18,520")
        #expect(last?.tone == .critical)
        #expect(last?.note == "De cada $100 que vende, pierde $10.")
        #expect(last?.percent == "−10%")
        #expect(last?.bar == 0)
    }

    @Test("given no sales, no percentages and no sentence per $100")
    func noSales() {
        let result = Self.result(sales: 0, returns: 0, cost: 0, yastas: 0, merma: 0, expenses: [("RENT", 8_500)])
        let lines = result.lines(seesMermaDetail: true)
        #expect(lines.allSatisfy { $0.percent == nil && $0.bar == nil })
        #expect(lines.last?.amount == "−$8,500")
        #expect(lines.last?.note == nil)
    }

    @Test("given more found than lost, merma adds")
    func recovered() {
        let merma = line(.merma, of: Self.result(merma: -300))
        #expect(merma?.amount == "+$300")
        #expect(merma?.tone == .positive)
    }

    @Test("given a manager, goods only: no expenses, no Yastás, and what's left of goods")
    func manager() {
        let lines = Self.result(expenses: nil).lines(seesMermaDetail: true)
        #expect(lines.map(\.kind) == [.sales, .cost, .gross, .merma, .leaves])
        #expect(lines.first?.label == "Ventas de productos")
        #expect(lines.last?.label == "Queda de la mercancía")
        #expect(lines.last?.amount == "$63,500")
        #expect(lines.last?.note == "Antes de renta, nómina y demás gastos.")
    }

    @Test("a manager's result comes from the dashboard: goods sold, their cost and merma")
    func fromTheDashboard() throws {
        let sales = #"{"totalRevenue":"184560","totalCOGS":"120380","grossProfit":"64180","totalUnitsSold":900,"totalSales":400}"#
        let goods = try #require(StoreResult(goods: JSONDecoder().decode(SalesSummary.self, from: Data(sales.utf8)), merma: "1320"))
        #expect(goods.leaves == 62_860)
        #expect(goods.expenses == nil)
        // No cost or merma from the server: no result, rather than a wrong one.
        let hidden = #"{"totalRevenue":"184560","totalUnitsSold":900,"totalSales":400}"#
        #expect(try StoreResult(goods: JSONDecoder().decode(SalesSummary.self, from: Data(hidden.utf8)), merma: "1320") == nil)
        #expect(try StoreResult(goods: JSONDecoder().decode(SalesSummary.self, from: Data(sales.utf8)), merma: nil) == nil)
    }

    @Test("each line opens its detail; Yastás and what it leaves open nothing")
    func details() {
        let result = Self.result()
        #expect(result.lines(seesMermaDetail: true).map(\.detail)
            == [.salesAndCost, .salesAndCost, .gross, nil, .merma, .expenses, .expenses, nil])
        #expect(line(.merma, of: result)?.note == "Vencido, dañado y faltantes, menos lo que apareció.")
    }

    @Test("given an accountant, merma opens nothing and says who sees it")
    func accountant() {
        let merma = Self.result().lines(seesMermaDetail: false).first { $0.kind == .merma }
        #expect(merma?.detail == nil)
        #expect(merma?.note == "Vencido, dañado y faltantes, menos lo que apareció. El detalle lo ven dueño y encargado.")
    }

    @Test("the profit report gives the same result as the server's")
    func fromTheReport() throws {
        let decoder = JSONDecoder()
        let revenue = try decoder.decode(PLRevenue.self, from: Data(#"{"sales":"100000","returns":"1500","yastasServiceRevenue":"900.50","total":"99400.50"}"#.utf8))
        let cost = try decoder.decode(PLCostOfGoodsSold.self, from: Data(#"{"productCosts":"60000","returns":"800","total":"59200"}"#.utf8))
        let expenses = try decoder.decode(PLOperatingExpenses.self, from: Data(#"{"byType":[{"type":"RENT","amount":"8000"}],"shrinkage":"300","total":"8300"}"#.utf8))
        let result = StoreResult(revenue: revenue, costOfSales: cost, expenses: expenses)
        // Server: 98,500 − 59,200 − 8,300 + 900.50
        #expect(result.leaves == Decimal(string: "31900.5"))
    }
}

/// Comparar: a column per store.
@Suite("Stores side by side")
struct StoreComparisonTests {
    private let oriente = StoreResultTests.result()
    private let lolita = StoreResultTests.result(sales: 125_300, returns: 500, cost: 79_870, yastas: 0, merma: 640,
                                                 expenses: [("RENT", 4_500), ("PAYROLL", 9_250)])

    @Test("expenses are one row, and a store without Yastás shows $0")
    func rows() {
        let rows = StoreResult.compare([oriente, lolita], seesMermaDetail: true)
        #expect(rows.map(\.label) == ["Ventas", "Costo de lo vendido", "Ganancia en mercancía", "Comisiones Yastás", "Merma",
                                      "Gastos de la sucursal", "Lo que deja la sucursal"])
        #expect(rows[3].cells.map { $0?.amount } == ["+$1,850", "$0"])
        #expect(rows[5].cells.map { $0?.amount } == ["−$18,725", "−$13,750"])
        #expect(rows[5].cells.map { $0?.percent } == ["10%", "11%"])
        #expect(rows[6].cells.map { $0?.amount } == ["$46,625", "$30,540"])
    }

    @Test("given no store with Yastás, no row for it")
    func noYastas() {
        #expect(!StoreResult.compare([lolita, lolita], seesMermaDetail: true).contains { $0.label == "Comisiones Yastás" })
    }

    @Test("given a store that didn't load, its cells are empty and the other stays")
    func missing() {
        let rows = StoreResult.compare([oriente, nil], seesMermaDetail: true)
        #expect(rows[0].cells.map { $0?.amount } == ["$185,200", nil])
    }
}
