import Foundation

// MARK: - Supplier Prices
//
// Board Proveedores ("Costos y proveedores"): one product's suppliers from cheapest to dearest, what
// each one leaves at the product's price, and how its cost has moved.

public enum SupplierPrices {
    public struct Record: Equatable, Sendable {
        let id: String, cost: Double, date: Date, source: String, isCurrent: Bool

        public init(id: String, cost: Double, date: Date, source: String, isCurrent: Bool) {
            (self.id, self.cost, self.date, self.source, self.isCurrent) = (id, cost, date, source, isCurrent)
        }
    }

    public struct Supplier: Equatable, Sendable {
        let id: String, name: String, cost: Double, isPreferred: Bool, records: [Record]
        /// Preferred because someone marked it, not because of the last receiving; nil: the server doesn't say.
        let isByHand: Bool?
        /// Still sells the product; false: only its history is left.
        let isListed: Bool

        public init(id: String, name: String, cost: Double, isPreferred: Bool, isByHand: Bool? = nil, isListed: Bool = true, records: [Record]) {
            (self.id, self.name, self.cost, self.isPreferred, self.records) = (id, name, cost, isPreferred, records)
            (self.isByHand, self.isListed) = (isByHand, isListed)
        }
    }

    /// What can be done with the preferred mark.
    public enum Action: Equatable, Sendable {
        case mark, keep, unmark

        public var title: String {
            switch self {
            case .mark: "Marcar como preferido"
            case .keep: "Dejar como preferido"
            case .unmark: "Quitar la marca"
            }
        }
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let isPreferred: Bool
        public let cost: Double
        /// "+$4.90 · 11% margen": against the cheapest, and at the product's price. Empty: nothing to compare.
        public let comparison: String
        public let isLowMargin: Bool
        /// "última recepción 10 nov · 3 registros"
        public let origin: String
        public let isOld: Bool
        /// Newest first.
        public let history: [Entry]
        public let action: Action?
        /// Why it's the preferred one, and until when.
        public let markNote: String?
    }

    public struct Entry: Equatable, Sendable, Identifiable {
        public let id: String
        public let date: String
        public let kind: String
        /// "▲ $2.54" against the cost before it; nil: the same, or the first one.
        public let change: String?
        public let isRise: Bool
        public let cost: Double
    }

    /// From this many months on, a cost may no longer be what the supplier charges.
    static let oldMonths = 6

    public static func rows(_ suppliers: [Supplier], price: Double?, lowMarginPct: Double = CostRiseWarning.defaultLowMarginPct,
                            now: Date = Date(), timeZone: TimeZone = .current) -> [Row] {
        let sorted = suppliers.sorted {
            (cents($0.cost), $0.isPreferred ? 0 : 1, $0.name) < (cents($1.cost), $1.isPreferred ? 0 : 1, $1.name)
        }
        let cheapest = sorted.first?.cost ?? 0
        return sorted.map { supplier in
            let margin = price.flatMap { Margin.percent(price: $0, cost: supplier.cost) }
            let extra = cents(supplier.cost) - cents(cheapest)
            let comparison = [extra > 0 ? "+\(ReportFormat.currency(extra / 100))" : nil,
                              margin.map { "\(Int($0.rounded()))% margen" }]
            let records = supplier.records.sorted { $0.date > $1.date }
            let current = records.first(where: \.isCurrent) ?? records.first
            let months = current.map { monthsAgo($0.date, now: now, timeZone: timeZone) } ?? 0
            return Row(id: supplier.id, name: supplier.name, isPreferred: supplier.isPreferred, cost: supplier.cost,
                       comparison: comparison.compactMap { $0 }.joined(separator: " · "),
                       isLowMargin: margin.map { $0 < lowMarginPct } ?? false,
                       origin: origin(current, count: records.count, months: months, now: now, timeZone: timeZone),
                       isOld: months >= oldMonths,
                       history: history(records, now: now, timeZone: timeZone),
                       action: action(supplier),
                       markNote: !supplier.isPreferred || supplier.isByHand == nil ? nil
                           : supplier.isByHand == true ? "Marcado a mano: sigue aunque recibas de otro."
                           : "Lo es por la última recepción: cambia al recibir de otro.")
        }
    }

    private static func action(_ supplier: Supplier) -> Action? {
        guard supplier.isListed, let isByHand = supplier.isByHand else { return nil }
        return !supplier.isPreferred ? .mark : isByHand ? .unmark : .keep
    }

    /// Costs that read the same are the same.
    private static func cents(_ cost: Double) -> Double { (cost * 100).rounded() }

    private static func origin(_ record: Record?, count: Int, months: Int, now: Date, timeZone: TimeZone) -> String {
        guard let record else { return "sin historial" }
        let day = DisplayDate.shortDay(record.date, now: now, timeZone: timeZone)
        let start = switch kind(record.source) {
        case "recepción": "última recepción \(day)"
        case "migración": "costo de migración · \(day)"
        case let other: "\(other) · \(day)"
        }
        let age = switch months {
        case ..<oldMonths: ""
        case ..<12: " · hace \(months) meses"
        case ..<24: " · hace 1 año"
        default: " · hace \(months / 12) años"
        }
        return "\(start) · \(count) \(count == 1 ? "registro" : "registros")\(age)"
    }

    private static func history(_ records: [Record], now: Date, timeZone: TimeZone) -> [Entry] {
        records.enumerated().map { index, record in
            let change = index + 1 < records.count ? cents(record.cost) - cents(records[index + 1].cost) : 0
            return Entry(id: record.id, date: DisplayDate.shortDay(record.date, now: now, timeZone: timeZone), kind: kind(record.source),
                         change: change != 0 ? "\(change > 0 ? "▲" : "▼") \(ReportFormat.currency(abs(change) / 100))" : nil,
                         isRise: change > 0, cost: record.cost)
        }
    }

    /// The server's `source`. MANUAL is a cost typed with a new product, or a receiving's corrected cost;
    /// QUOTE, a price saved without receiving.
    private static func kind(_ source: String) -> String {
        switch source {
        case "INVENTORY_UPDATE": "recepción"
        case "MIGRATION", "MIGRATION_HISTORY": "migración"
        case "MANUAL": "capturado a mano"
        case "QUOTE": "cotización"
        default: "otro"
        }
    }

    private static func monthsAgo(_ date: Date, now: Date, timeZone: TimeZone) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.dateComponents([.month], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).month ?? 0
    }
}
