import Foundation
import Testing
@testable import FarmaciaKit

struct ReportMenuTests {
    private func report(gross: String? = "64180", net: String? = nil, stock: String? = "412380.4", received: String? = "130870") throws -> DashboardReport {
        func field(_ name: String, _ value: String?) -> String { value.map { #","\#(name)":"\#($0)""# } ?? "" }
        let profit = net.map { #","netProfit":{"amount":"\#($0)","marginPercent":"25"}"# } ?? ""
        let json = """
            {"period":{},"sales":{"totalRevenue":"100","totalUnitsSold":1,"totalSales":1\(field("grossProfit", gross))},
            "inventory":{"totalUnits":1,"totalProducts":1\(field("totalValue", stock))},"adjustments":{"totalAdjustments":0},
            "receivings":{"totalReceivings":1,"totalQuantity":1\(field("totalCost", received))}\(profit)}
            """
        return try JSONDecoder().decode(DashboardReport.self, from: Data(json.utf8))
    }

    @Test("given an owner, Resultados should show what the store leaves")
    func owner() throws {
        let menu = ReportMenu(try report(net: "46624.83"))
        #expect(menu.results == .init(text: "$46,625", detail: "lo que deja, este mes", tone: .positive))
        #expect(menu.stock == .init(text: "$412,380", detail: "hoy"))
        #expect(menu.purchases == .init(text: "$130,870", detail: "este mes"))
    }

    @Test("given a store that loses money, should show it in red")
    func loss() throws {
        #expect(ReportMenu(try report(net: "-500")).results == .init(text: "−$500", detail: "lo que deja, este mes", tone: .critical))
    }

    @Test("given a manager, Resultados should show the profit on goods only")
    func manager() throws {
        #expect(ReportMenu(try report()).results == .init(text: "$64,180", detail: "en mercancía, este mes", tone: .positive))
    }

    @Test("given figures the server didn't send, should show none")
    func missing() throws {
        let menu = ReportMenu(try report(gross: nil, stock: nil, received: nil))
        #expect(menu.results == nil && menu.stock == nil && menu.purchases == nil)
    }

    @Test("given someone looking for a removed report, should say where it went, without Gastos for a manager")
    func moved() {
        #expect(ReportMenu.movedTitle(seesExpenses: true) == "¿Buscas Costo, Margen, Ajustes o Gastos?")
        #expect(ReportMenu.movedText(seesExpenses: true)
                == "Ahora están en Resultados: toca Costo, Ganancia, Merma o Gastos para ver el detalle.")
        #expect(ReportMenu.movedTitle(seesExpenses: false) == "¿Buscas Costo, Margen o Ajustes?")
        #expect(ReportMenu.movedText(seesExpenses: false)
                == "Ahora están en Resultados: toca Costo, Ganancia o Merma para ver el detalle.")
    }
}
