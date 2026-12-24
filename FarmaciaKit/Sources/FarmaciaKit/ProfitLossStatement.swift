import Foundation

// MARK: - Profit and Loss Statement
//
// GET /inventory/reports/profit-loss, section by section. Each section's rows add up to the total
// the server sends for it, so the statement never shows a total its rows don't explain.

public struct StatementLine: Equatable, Sendable {
    public let label: String
    /// Always as the server sent it; `adds` gives the sign.
    public let amount: String
    public let adds: Bool
    /// An expense's type, to name it; nil for the fixed rows.
    public var type: String?

    init(label: String, amount: String, adds: Bool, type: String? = nil) {
        self.label = label
        self.amount = amount
        self.adds = adds
        self.type = type
    }

    /// Nil when there's nothing to show: zero, or an older server.
    fileprivate static func ifAny(_ label: String, _ amount: String?, adds: Bool) -> StatementLine? {
        guard let amount, let value = StoreMonthResult.decimal(amount), value != 0 else { return nil }
        return StatementLine(label: label, amount: amount, adds: adds)
    }
}

public struct PLRevenue: Decodable, Sendable {
    public let sales: String
    public let returns: String?
    public let yastasServiceRevenue: String?
    public let total: String

    public var lines: [StatementLine] {
        [StatementLine(label: "Total de Ventas", amount: sales, adds: true),
         .ifAny("Devoluciones", returns, adds: false),
         .ifAny("Comisiones Yastás", yastasServiceRevenue, adds: true)].compactMap { $0 }
    }
}

public struct PLCostOfGoodsSold: Decodable, Sendable {
    public let productCosts: String
    /// Cost of the units that came back.
    public let returns: String?
    public let total: String

    public var lines: [StatementLine] {
        [StatementLine(label: "Costos de Productos", amount: productCosts, adds: false),
         .ifAny("Costo de lo devuelto", returns, adds: true)].compactMap { $0 }
    }
}

public struct ExpenseBreakdown: Decodable, Sendable {
    public let type: String
    public let amount: String

    fileprivate var line: StatementLine { StatementLine(label: type, amount: amount, adds: false, type: type) }
}

public struct PLOperatingExpenses: Decodable, Sendable {
    public struct General: Decodable, Sendable {
        public let byType: [ExpenseBreakdown]
        public let total: String
    }

    /// The stores' expenses; the general ones come apart.
    public let byType: [ExpenseBreakdown]
    /// Only for the whole business: a store's result doesn't count them.
    public let general: General?
    /// Net merma: losses − recovered.
    public let shrinkage: String
    /// Merma split into its parts; nil from older servers.
    public let shrinkageLosses: String?
    public let shrinkageRecovered: String?
    /// Stores + general + net merma.
    public let total: String

    /// The stores' expenses, then merma. Losses and recoveries apart, so merma isn't a negative
    /// number; without the losses only the net figure is safe to show.
    public var lines: [StatementLine] {
        byType.map(\.line)
            + [StatementLine(label: "Merma", amount: shrinkageLosses ?? shrinkage, adds: false),
               shrinkageLosses == nil ? nil : .ifAny("Mercancía recuperada", shrinkageRecovered, adds: true)].compactMap { $0 }
    }

    public var generalLines: [StatementLine] { general?.byType.map(\.line) ?? [] }
}
