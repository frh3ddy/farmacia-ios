import Foundation

/// What a Conteo general found (`GET /inventory/stock-counts/:id/report`), while it's open or after.
public struct StockCountReport: Decodable, Equatable, Sendable {
    public struct Count: Decodable, Equatable, Sendable {
        public let id: String
        public let startedAt: Date
        public let endedAt: Date?
        public let affectsProfit: Bool?
        /// False for a count from before the choice existed: it only corrects the stock.
        public let canAffectProfit: Bool
        /// False: a product counted more than once may be missing.
        public let complete: Bool
    }

    public struct Totals: Decodable, Equatable, Sendable {
        public let countedProducts: Int
        public let missingUnits: Int
        public let missingCost: Double
        public let extraUnits: Int
        public let extraCost: Double
        /// What the profit loses if the count goes there; negative: what it gains.
        public let netCost: Double
        public let unknownCostProducts: Int
        public let zeroedProducts: Int
    }

    /// A product whose stock changed. Negative: missing.
    public struct Difference: Decodable, Identifiable, Equatable, Sendable {
        public var id: String { productId }
        public let productId: String
        public let name: String
        public let units: Int
        public let cost: Double
        public let unknownCost: Bool

        public var unitsText: String { "\(units < 0 ? "−" : units > 0 ? "+" : "")\(abs(units)) \(abs(units) == 1 ? "ud" : "uds")" }

        public var costText: String {
            if unknownCost, cost == 0 { return "Sin costo" }
            return (cost < 0 ? "−" : "+") + ReportFormat.currency(abs(cost))
        }
    }

    public struct Uncounted: Decodable, Identifiable, Equatable, Sendable {
        public var id: String { productId }
        public let productId: String
        public let name: String
        public let units: Int
        public let value: Double
    }

    public let count: Count
    public let totals: Totals
    public let products: [Difference]
    /// Nil on a count that ended before this was saved.
    public let uncounted: [Uncounted]?

    public var isOpen: Bool { count.endedAt == nil }
    public var missing: [Difference] { products.filter { $0.units < 0 }.sorted { abs($0.cost) > abs($1.cost) } }
    public var extra: [Difference] { products.filter { $0.units > 0 }.sorted { abs($0.cost) > abs($1.cost) } }

    /// Recounted at another cost: no units, but it's in the net cost.
    public var sameUnits: [Difference] { products.filter { $0.units == 0 && abs($0.cost) >= 0.005 }.sorted { abs($0.cost) > abs($1.cost) } }

    /// After a failed save: the count did end; nil while it's open.
    public func endedText(chosen: Bool?) -> String? {
        if isOpen { return nil }
        return chosen == choice ? "El conteo sí terminó, con la opción que elegiste." : "El conteo ya terminó con la otra opción. Guarda para cambiarla."
    }

    public var uncountedText: String? {
        guard let uncounted else { return nil }
        if uncounted.isEmpty { return "Todo contado" }
        return "\(uncounted.count) \(uncounted.count == 1 ? "producto" : "productos") sin contar · \(ReportFormat.currency(uncounted.reduce(0) { $0 + $1.value }))"
    }

    /// What the figures leave out.
    public var notes: [String] {
        let unknown = totals.unknownCostProducts
        return [
            unknown == 0 ? nil : "\(unknown) \(unknown == 1 ? "producto" : "productos") sin costo: la diferencia real puede ser mayor.",
            count.complete ? nil : "Este conteo empezó antes del cambio: puede faltar algún producto contado más de una vez.",
        ].compactMap { $0 }
    }

    /// Whether the differences go to the profit; nil: not chosen yet, so nothing is preselected.
    public var choice: Bool? { count.canAffectProfit ? count.affectsProfit : false }

    public static func canSave(chosen: Bool?, current: Bool?) -> Bool { chosen != nil && chosen != current }

    /// Counting it in the profit lands on the day the count ends.
    public func profitText(now: Date = Date(), timeZone: TimeZone = .current) -> String {
        // To the cent: a rounding remainder isn't a loss.
        let cents = (totals.netCost * 100).rounded() / 100
        if cents == 0 { return "La utilidad no cambia: las diferencias suman $0." }
        let month = DisplayDate.month(count.endedAt ?? now, timeZone: timeZone).lowercased()
        return "\(cents > 0 ? "Baja" : "Sube") \(ReportFormat.currency(abs(cents))) la utilidad de \(month)."
    }
}

/// A row of the store's counts (`GET /inventory/stock-counts`).
public struct StockCountSummary: Decodable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let startedAt: Date
    public let endedAt: Date?
    public let countedProducts: Int
    public let affectsProfit: Bool?

    /// The open one has its own card.
    public static func past(_ counts: [Self]) -> [Self] { counts.filter { $0.endedAt != nil } }

    public var detail: String {
        "\(countedProducts) \(countedProducts == 1 ? "producto contado" : "productos contados") · "
            + (affectsProfit == true ? "Contado en la utilidad" : "Solo existencias")
    }
}

/// Ends a count (`affectsProfit` required by the app), or changes its choice later.
public struct StockCountChoiceRequest: Encodable, Equatable, Sendable {
    public let locationId: String
    public let affectsProfit: Bool

    public init(locationId: String, affectsProfit: Bool) {
        self.locationId = locationId
        self.affectsProfit = affectsProfit
    }
}
