import Foundation

// MARK: - Reportes
//
// The figure beside each report (board Reportes): the session store's, the one each report opens on.

public struct ReportMenu: Equatable, Sendable {
    public struct Figure: Equatable, Sendable {
        public let text: String
        public let detail: String
        public let tone: Tone

        init(text: String, detail: String, tone: Tone = .neutral) {
            self.text = text
            self.detail = detail
            self.tone = tone
        }
    }

    /// What the store leaves; for a manager, whom the server doesn't send it, the profit on goods.
    public let results: Figure?
    public let stock: Figure?
    public let purchases: Figure?

    /// `report`: this month's.
    public init(_ report: DashboardReport) {
        func pesos(_ text: String?) -> String? { StoreMonthResult.decimal(text).map { StoreMonthResult.pesos($0) } }
        if let leaves = StoreMonthResult(report).leaves {
            results = Figure(text: leaves.text, detail: "lo que deja, este mes", tone: leaves.tone)
        } else {
            results = StoreMonthResult.decimal(report.sales.grossProfit).map {
                Figure(text: StoreMonthResult.pesos($0), detail: "en mercancía, este mes", tone: $0 > 0 ? .positive : $0 < 0 ? .critical : .neutral)
            }
        }
        stock = pesos(report.inventory.totalValue).map { Figure(text: $0, detail: "hoy") }
        purchases = pesos(report.receivings.totalCost).map { Figure(text: $0, detail: "este mes") }
    }

    // MARK: The removed reports

    public static func movedTitle(seesExpenses: Bool) -> String {
        seesExpenses ? "¿Buscas Costo, Margen, Ajustes o Gastos?" : "¿Buscas Costo, Margen o Ajustes?"
    }

    public static func movedText(seesExpenses: Bool) -> String {
        "Ahora están en Resultados: toca Costo, Ganancia\(seesExpenses ? ", Merma o Gastos" : " o Merma") para ver el detalle."
    }
}
