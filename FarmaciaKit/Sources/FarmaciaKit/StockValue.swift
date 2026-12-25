import Foundation

// MARK: - Stock Value
//
// Board Valuación: what the stock on the shelves cost, what of it expires, how long it has been there
// and which products hold the most money.

public struct StockValue: Equatable, Sendable {
    public struct Part: Equatable, Sendable {
        public let value: Decimal
        public let products: Int

        public init(value: Decimal, products: Int) {
            self.value = value
            self.products = products
        }
    }

    public struct Age: Equatable, Sendable, Identifiable {
        public let label: String
        public let value: Decimal
        /// 0…1 of the shelves' value.
        public let share: Double
        public var percent: String { "\(Int((share * 100).rounded()))%" }
        public var id: String { label }
    }

    public struct Product: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let subtitle: String
        public let value: Decimal
    }

    public static let topCount = 5

    public let onHand: Decimal
    /// Between stores, not received yet; nil for a single store.
    public let inTransit: Decimal?
    public let units: Int
    public let expired: Part
    /// Expires within `Expiry.warningDays`.
    public let soon: Part
    public let ages: [Age]
    public let top: [Product]
    /// The products after `top`; nil when there are none.
    public let rest: Part?

    public var total: Decimal { onHand + (inTransit ?? 0) }

    public var subtitle: String {
        let pieces = "\(units.formatted(.number.locale(Self.locale))) \(units == 1 ? "pieza" : "piezas") en estante"
        guard units > 0 else { return pieces }
        let average = NSDecimalNumber(decimal: onHand / Decimal(units)).doubleValue
        return "\(pieces) · costo promedio \(ReportFormat.currency(average))"
    }

    /// Of the whole business: what the listed stores leave out. nil: nothing, or a store didn't load.
    public func otherStores(besides stores: [Decimal?]) -> Decimal? {
        guard !stores.contains(nil) else { return nil }
        let left = stores.reduce(onHand) { $0 - ($1 ?? 0) }
        return left > 0 ? left : nil
    }

    public init(_ report: ValuationReport, now: Date = Date(), timeZone: TimeZone = .current) {
        let shelves = Self.decimal(report.summary.totalValue)
        onHand = shelves
        inTransit = report.summary.inTransitValue.map(Self.decimal)
        units = report.summary.totalUnits

        func part(_ tone: Tone) -> Part {
            let lots = report.byProduct.map { product in
                (product.batches ?? []).filter { lot in
                    lot.quantity > 0 && lot.expiryDate.map {
                        Expiry.tone(daysUntil: Expiry.daysUntil($0, now: now, timeZone: timeZone)) == tone
                    } ?? false
                }
            }.filter { !$0.isEmpty }
            return Part(value: lots.joined().reduce(0) { $0 + Self.decimal($1.value) }, products: lots.count)
        }
        expired = part(.critical)
        soon = part(.caution)

        ages = report.agingSummary.map { aging in
            [("Menos de 30 días", aging.under30Days), ("30 a 60 días", aging.days30to60),
             ("60 a 90 días", aging.days60to90), ("Más de 90 días", aging.over90Days)].map { label, bucket in
                let value = Self.decimal(bucket.value)
                let share = shelves > 0 ? NSDecimalNumber(decimal: value / shelves).doubleValue : 0
                return Age(label: label, value: value, share: share)
            }
        } ?? []

        let sorted = report.byProduct.map { ($0, Self.decimal($0.totalValue)) }
            .sorted { ($1.1, $0.0.productName) < ($0.1, $1.0.productName) }
        top = sorted.prefix(Self.topCount).map { product, value in
            let oldest = (product.batches ?? []).filter { $0.quantity > 0 }.map(\.age).max()
            let pieces = "\(product.totalQuantity.formatted(.number.locale(Self.locale))) \(product.totalQuantity == 1 ? "pza" : "pzas")"
            let age = oldest.map { " · lote más antiguo: \($0) \($0 == 1 ? "día" : "días")" } ?? ""
            return Product(id: product.productId, name: product.productName, subtitle: pieces + age, value: value)
        }
        let others = sorted.dropFirst(Self.topCount)
        rest = others.isEmpty ? nil : Part(value: others.reduce(0) { $0 + $1.1 }, products: others.count)
    }

    private static let locale = Locale(identifier: "es_MX")

    private static func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}
