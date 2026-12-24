import Foundation

// MARK: - Vencidos y por vencer (Alertas)
//
// One row per product and section. Lots are split by their calendar day (`Expiry`),
// so a product with an expired lot and a later one shows in both, counted once.

public struct ExpiryAlerts: Equatable, Sendable {
    public struct Row: Identifiable, Equatable, Sendable {
        public let productId: String
        public let name: String
        public let units: Int
        public let lots: Int
        /// At cost; nil for a cashier.
        public let cash: Double?
        /// The first lot's expiry day.
        public let day: Date
        public let days: Int

        public var id: String { productId }

        public var detail: String {
            let units = lots > 1 ? "\(ExpiryAlerts.units(units)) en \(lots) lotes" : ExpiryAlerts.units(units)
            guard days > 0 else { return "\(units) · \(days == 0 ? "vence hoy" : "venció el \(Expiry.display(day))")" }
            return "\(units) · vence el \(Expiry.display(day)), en \(days) \(days == 1 ? "día" : "días")"
        }

        public var figure: String { cash.map { ReportFormat.currency($0) } ?? ExpiryAlerts.units(units) }
        public var figureNote: String? { cash == nil ? nil : "a costo" }
    }

    public let expired: [Row]
    public let soon: [Row]
    /// Units in the lots that expire on the next day to come.
    private var nextUnits = 0

    init(expired: [Row], soon: [Row]) {
        self.expired = expired
        self.soon = soon
    }

    public init(products: [ExpiringProduct], now: Date = Date(), timeZone: TimeZone = .current) {
        var expired: [Row] = [], soon: [Row] = [], unitsByDay: [Int: Int] = [:]
        for product in products {
            let lots = product.batches.filter { $0.quantity > 0 }
                .map { (lot: $0, days: Expiry.daysUntil($0.expiryDate, now: now, timeZone: timeZone)) }
                .sorted { $0.days < $1.days }
            func row(_ lots: [(lot: ExpiringBatchInfo, days: Int)]) -> Row? {
                guard let first = lots.first else { return nil }
                let cash = lots.compactMap(\.lot.cashValue)
                return Row(productId: product.productId, name: product.productName, units: lots.reduce(0) { $0 + $1.lot.quantity },
                           lots: lots.count, cash: cash.count == lots.count ? cash.reduce(0, +) : nil, day: first.lot.expiryDate, days: first.days)
            }
            // Same rule as `Expiry.tone`: expired from the start of its day.
            if let row = row(lots.filter { $0.days <= 0 }) { expired.append(row) }
            if let row = row(lots.filter { $0.days > 0 }) { soon.append(row) }
            for lot in lots where lot.days > 0 { unitsByDay[lot.days, default: 0] += lot.lot.quantity }
        }
        self.expired = expired.sorted { ($0.days, $0.name) < ($1.days, $1.name) }
        self.soon = soon.sorted { ($0.days, $0.name) < ($1.days, $1.name) }
        nextUnits = unitsByDay.min { $0.key < $1.key }?.value ?? 0
    }

    public var productCount: Int { Set((expired + soon).map(\.productId)).count }

    /// "3 uds vencidas · $123.00 a costo · 6 vencen en 18 d"
    public var summary: String {
        var parts: [String] = []
        if !expired.isEmpty {
            let units = expired.reduce(0) { $0 + $1.units }, cash = expired.compactMap(\.cash)
            parts.append(units == 1 ? "1 ud vencida" : "\(units) uds vencidas")
            if cash.count == expired.count { parts.append("\(ReportFormat.currency(cash.reduce(0, +))) a costo") }
        }
        if let days = soon.first?.days { parts.append("\(nextUnits) \(nextUnits == 1 ? "vence" : "vencen") en \(days) d") }
        return parts.joined(separator: " · ")
    }

    fileprivate static func units(_ n: Int) -> String { n == 1 ? "1 ud" : "\(n) uds" }
}
