import Foundation

// MARK: - Vencidos y por vencer (Alertas)
//
// Sections by what to do, from the month printed on the box (a lot is saved as its 1st, see `MonthYear`). People
// don't want a medicine in the month before its printed one, so that month is the last chance to sell it.
// One row per product and section; a product with lots in two sections shows in both, counted once.

public struct ExpiryAlerts: Equatable, Sendable {
    public struct Row: Identifiable, Equatable, Sendable {
        public let productId: String
        public let name: String
        public let units: Int
        public let lots: Int
        /// At cost; nil for a cashier.
        public let cash: Double?
        /// Until the first lot's expiry day.
        public let days: Int
        /// The first lot's printed month, from this one (0).
        let monthsAhead: Int
        /// "vence en enero"
        let when: String

        public var id: String { productId }

        public var detail: String {
            let units = lots > 1 ? "\(ExpiryAlerts.units(units)) en \(lots) lotes" : ExpiryAlerts.units(units)
            return "\(units) · \(when)"
        }

        public var figure: String { cash.map { ReportFormat.currency($0) } ?? ExpiryAlerts.units(units) }
        public var figureNote: String? { cash == nil ? nil : "a costo" }
    }

    public struct Section: Identifiable, Equatable, Sendable {
        public let title: String
        public let advice: String
        public let tone: Tone
        public let rows: [Row]

        public var id: String { title }
    }

    /// Days to ask the server for: the longest stretch from a day to the 1st of the third month after it (1 Jul → 1 Oct).
    public static let windowDays = 92
    private static let lastMonthAhead = 3

    /// Off the shelf: expired from the start of its day, the same rule as `Expiry.tone`.
    public let expired: [Row]
    /// Printed this month or next.
    public let lastChance: [Row]
    /// Printed two or three months ahead.
    public let soon: [Row]
    /// "6 vencen en enero": the units of the next month to expire.
    private let next: String?

    public init(products: [ExpiringProduct], now: Date = Date(), timeZone: TimeZone = .current) {
        typealias Dated = (lot: ExpiringBatchInfo, days: Int, month: MonthYear, ahead: Int)
        let utc = TimeZone(identifier: "UTC")!
        let today = MonthYear(date: now, timeZone: timeZone)
        var expired: [Row] = [], lastChance: [Row] = [], soon: [Row] = [], unitsByMonth: [Int: (units: Int, month: MonthYear)] = [:]
        for product in products {
            let lots: [Dated] = product.batches.filter { $0.quantity > 0 }
                .map {
                    let month = MonthYear(date: $0.expiryDate, timeZone: utc)
                    return ($0, Expiry.daysUntil($0.expiryDate, now: now, timeZone: timeZone), month, month.months(since: today))
                }
                .filter { $0.ahead <= Self.lastMonthAhead }
                .sorted { $0.days < $1.days }
            func row(_ lots: [Dated]) -> Row? {
                guard let first = lots.first else { return nil }
                let cash = lots.compactMap(\.lot.cashValue)
                let sameMonth = lots.allSatisfy { $0.month == first.month }
                let when = Self.when(first.month, ahead: first.ahead, past: first.ahead < 0 || (first.days <= 0 && !first.lot.isFirstOfMonth),
                                     plural: lots.count > 1 && sameMonth)
                return Row(productId: product.productId, name: product.productName, units: lots.reduce(0) { $0 + $1.lot.quantity },
                           lots: lots.count, cash: cash.count == lots.count ? cash.reduce(0, +) : nil, days: first.days,
                           monthsAhead: first.ahead, when: sameMonth ? when : "el primero \(when)")
            }
            if let row = row(lots.filter { $0.days <= 0 }) { expired.append(row) }
            if let row = row(lots.filter { $0.days > 0 && $0.ahead <= 1 }) { lastChance.append(row) }
            if let row = row(lots.filter { $0.days > 0 && $0.ahead > 1 }) { soon.append(row) }
            for lot in lots where lot.days > 0 { unitsByMonth[lot.ahead, default: (0, lot.month)].units += lot.lot.quantity }
        }
        self.expired = Self.sorted(expired)
        self.lastChance = Self.sorted(lastChance)
        self.soon = Self.sorted(soon)
        next = unitsByMonth.min { $0.key < $1.key }.map { ahead, next in
            "\(next.units) \(Self.when(next.month, ahead: ahead, past: false, plural: next.units != 1))"
        }
    }

    public var productCount: Int { Set((expired + lastChance + soon).map(\.productId)).count }

    /// The sections that have lots, in the order to work through them.
    public var sections: [Section] {
        [Section(title: "Retirar", advice: "Regístralos como merma desde el producto.", tone: .critical, rows: expired),
         Section(title: "Última oportunidad",
                 advice: "Casi nadie los quiere un mes antes de vencer. Revisa si el proveedor los acepta; si no, 30–50% de descuento.",
                 tone: .caution, rows: lastChance),
         Section(title: "Vender pronto",
                 advice: "Ponlos al frente. Cuenta el lote en el estante y da 15–20% de descuento solo a lo que no se venderá a tiempo.",
                 tone: .caution, rows: soon)]
            .filter { !$0.rows.isEmpty }
    }

    /// "3 uds por retirar · $123.00 a costo · 6 vencen en enero"
    public var summary: String {
        var parts: [String] = []
        if !expired.isEmpty {
            let cash = expired.compactMap(\.cash)
            parts.append("\(Self.units(expired.reduce(0) { $0 + $1.units })) por retirar")
            if cash.count == expired.count { parts.append("\(ReportFormat.currency(cash.reduce(0, +))) a costo") }
        }
        if let next { parts.append(next) }
        return parts.joined(separator: " · ")
    }

    /// By month; within one, the most money first (units for a cashier).
    private static func sorted(_ rows: [Row]) -> [Row] {
        rows.sorted { a, b in
            if a.monthsAhead != b.monthsAhead { return a.monthsAhead < b.monthsAhead }
            let (x, y) = (a.cash ?? Double(a.units), b.cash ?? Double(b.units))
            return x != y ? x > y : a.name < b.name
        }
    }

    /// "vence en enero", "vence este mes", "venció en octubre"; with the year from 12 months back.
    private static func when(_ month: MonthYear, ahead: Int, past: Bool, plural: Bool) -> String {
        let verb = past ? (plural ? "vencieron" : "venció") : (plural ? "vencen" : "vence")
        guard ahead != 0 else { return "\(verb) este mes" }
        return "\(verb) en \(MonthYear.monthNames[month.month - 1].lowercased())\(ahead <= -12 ? " de \(month.year)" : "")"
    }

    fileprivate static func units(_ n: Int) -> String { n == 1 ? "1 ud" : "\(n) uds" }
}

private extension ExpiringBatchInfo {
    /// Saved from a printed month, not a full date: all that month the box still says it expires in it.
    var isFirstOfMonth: Bool {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.component(.day, from: expiryDate) == 1
    }
}
