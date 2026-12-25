import Foundation
import Testing
@testable import FarmaciaKit

/// Inicio's "Lo que deja {sucursal}" card, from GET /inventory/reports/dashboard.
@Suite("What the store leaves this month")
struct StoreMonthResultTests {
    /// The board's November in Oriente. `profit`: the blocks only owner and accountant get.
    private func report(sales: String = "185200", cogs: String = "120380", gross: String? = "64820", yastas: String = "1850",
                        merma: String = "1320", expensesTotal: String = "20045.17", net: String = "46624.83",
                        profit: Bool = true, topMerma: String? = nil) throws -> DashboardReport {
        let cost = gross.map { #","totalCOGS":"\#(cogs)","grossProfit":"\#($0)""# } ?? ""
        let owner = profit ? """
            ,"operatingExpenses":{"total":"\(expensesTotal)","byType":[],"shrinkage":"\(merma)"},
            "netProfit":{"amount":"\(net)","marginPercent":"25","yastasServiceRevenue":"\(yastas)","salesRevenue":"\(sales)","costOfSales":"\(cogs)"}
            """ : ""
        let json = """
            {"period":{},"sales":{"totalRevenue":"\(sales)","totalUnitsSold":10,"totalSales":5\(cost)},
            "inventory":{"totalUnits":1,"totalProducts":1},"adjustments":{"totalAdjustments":0},
            "receivings":{"totalReceivings":0,"totalQuantity":0}\(topMerma.map { #","shrinkage":"\#($0)""# } ?? "")\(owner)}
            """
        return try JSONDecoder().decode(DashboardReport.self, from: Data(json.utf8))
    }

    @Test("given the board's month, should show its rows, in whole pesos and as a share of sales")
    func owner() throws {
        let result = StoreMonthResult(try report())
        #expect(result.leaves == .init(text: "$46,625", tone: .positive))
        #expect(result.perHundred == "$25 de cada $100 vendidos")
        #expect(result.rows == [
            .init(label: "Ventas", amount: "$185,200", detail: "5 ventas"),
            .init(label: "Ganancia en mercancía", amount: "$64,820", percent: "35%"),
            .init(label: "Comisiones Yastás", amount: "+$1,850"),
            .init(label: "Merma", amount: "−$1,320", percent: "1%", tone: .critical),
            .init(label: "Gastos de la sucursal", amount: "−$18,725", percent: "10%"),
        ])
    }

    @Test("given a manager, should show only sales and profit on goods")
    func manager() throws {
        let result = StoreMonthResult(try report(profit: false))
        #expect(result.leaves == nil && result.perHundred == nil)
        #expect(result.rows.map(\.label) == ["Ventas", "Ganancia en mercancía"])
    }

    @Test("given a manager and a server that sends merma apart, should show the owner's figure")
    func managerMerma() throws {
        let rows = StoreMonthResult(try report(profit: false, topMerma: "1320")).rows
        #expect(rows.map(\.label) == ["Ventas", "Ganancia en mercancía", "Merma"])
        #expect(rows[2] == .init(label: "Merma", amount: "−$1,320", percent: "1%", tone: .critical))
    }

    @Test("given a cashier, whose report has no costs, should show only sales")
    func cashier() throws {
        #expect(StoreMonthResult(try report(gross: nil, profit: false)).rows.map(\.label) == ["Ventas"])
    }

    @Test("given a month that loses money, should be red and say no share")
    func loss() throws {
        let result = StoreMonthResult(try report(net: "-1200.4"))
        #expect(result.leaves == .init(text: "−$1,200", tone: .critical))
        #expect(result.perHundred == nil)
    }

    @Test("given the 1st before any sale, should show zeros without shares, and hide Yastás and merma")
    func noSales() throws {
        let result = StoreMonthResult(try report(sales: "0", cogs: "0", gross: "0", yastas: "0", merma: "0", expensesTotal: "0", net: "0"))
        #expect(result.leaves == .init(text: "$0", tone: .neutral))
        #expect(result.perHundred == nil)
        #expect(result.rows == [.init(label: "Ventas", amount: "$0", detail: "5 ventas"), .init(label: "Ganancia en mercancía", amount: "$0"),
                                .init(label: "Gastos de la sucursal", amount: "$0")])
    }

    @Test("merma on its own: the figure, $0 when nothing was lost, nil when the server didn't send it")
    func mermaFigure() throws {
        #expect(StoreMonthResult(try report()).merma == "−$1,320")
        #expect(StoreMonthResult(try report(merma: "0", expensesTotal: "0")).merma == "$0")
        #expect(StoreMonthResult(try report(profit: false)).merma == nil)
    }

    @Test("given more stock found than lost, merma should add")
    func recovered() throws {
        let rows = StoreMonthResult(try report(merma: "-300", expensesTotal: "18425.17")).rows
        #expect(rows[3] == .init(label: "Merma", amount: "+$300"))
        #expect(rows[4].amount == "−$18,725")
    }
}
