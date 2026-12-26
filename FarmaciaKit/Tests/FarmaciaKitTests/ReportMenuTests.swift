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

    @Test("given someone looking for a removed report, should name only what their role can open in Resultados", arguments: [
        (StaffRole.owner, "¿Buscas Costo, Margen, Ajustes o Gastos?", "Costo, Ganancia, Merma o Gastos"),
        (.manager, "¿Buscas Costo, Margen o Ajustes?", "Costo, Ganancia o Merma"),
        (.accountant, "¿Buscas Costo, Margen o Gastos?", "Costo, Ganancia o Gastos"),
    ])
    func moved(role: StaffRole, title: String, rows: String) {
        #expect(ReportMenu.movedTitle(role) == title)
        #expect(ReportMenu.movedText(role) == "Ahora están en Resultados: toca \(rows) para ver el detalle.")
    }
}
