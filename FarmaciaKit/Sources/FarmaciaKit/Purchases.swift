import Foundation

// MARK: - Purchases
//
// Board Recepciones: what arrived from suppliers and what it cost, by supplier and by product.

public struct Purchases: Equatable, Sendable {
    public struct Supplier: Equatable, Sendable, Identifiable {
        /// nil: received without choosing one.
        public let supplierId: String?
        public let name: String
        public let detail: String
        public let cost: Decimal
        /// 0…1 of the largest supplier's cost.
        public let share: Double
        public var id: String { supplierId ?? "" }
    }

    public struct Product: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let detail: String
        public let cost: Decimal
        /// 0…1 of the largest product's cost.
        public let share: Double
    }

    /// The products after `top`, in one line.
    public struct Rest: Equatable, Sendable {
        public let label: String
        public let cost: Decimal
    }

    public static let topCount = 5

    public let cost: Decimal
    public let pieces: Int
    public let receivings: Int
    /// From most to least; the ones received without supplier, last.
    public let suppliers: [Supplier]
    /// From most to least.
    public let products: [Product]

    public var isEmpty: Bool { receivings == 0 }
    public var top: [Product] { Array(products.prefix(Self.topCount)) }

    /// nil: `top` has them all.
    public var rest: Rest? {
        let others = products.dropFirst(Self.topCount)
        guard !others.isEmpty else { return nil }
        return Rest(label: others.count == 1 ? "y 1 producto más" : "y \(Self.number(others.count)) productos más",
                    cost: others.reduce(0) { $0 + $1.cost })
    }

    public init(_ report: ReceivingSummaryReport) {
        cost = Self.decimal(report.summary.totalCost)
        pieces = report.summary.totalQuantity
        receivings = report.summary.totalReceivings

        let bySupplier = report.bySupplier.map { ($0, Self.decimal($0.totalCost)) }.sorted {
            let isLast = ($0.0.supplierId == nil, $1.0.supplierId == nil)
            if isLast.0 != isLast.1 { return isLast.1 }
            return ($1.1, $0.0.supplierName) < ($0.1, $1.0.supplierName)
        }
        let topSupplier = bySupplier.map(\.1).max() ?? 0
        suppliers = bySupplier.map { row, cost in
            let detail = Self.counts(row.receivingCount, row.totalQuantity)
                + (row.supplierId == nil ? " · recibidas sin elegir proveedor" : "")
            return Supplier(supplierId: row.supplierId, name: row.supplierName, detail: detail, cost: cost,
                            share: Self.share(cost, of: topSupplier))
        }

        let byProduct = report.byProduct.map { ($0, Self.decimal($0.totalCost)) }
            .sorted { ($1.1, $0.0.productName) < ($0.1, $1.0.productName) }
        let topProduct = byProduct.first?.1 ?? 0
        products = byProduct.map { row, cost in
            let average = ReportFormat.currency(Double(row.averageCost) ?? 0)
            let detail = "\(Self.counts(row.receivingCount, row.totalQuantity)) a \(average)"
                + (row.totalQuantity == 1 ? "" : " en promedio")
            return Product(id: row.productId, name: row.productName, detail: detail, cost: cost,
                           share: Self.share(cost, of: topProduct))
        }
    }

    private static func counts(_ receivings: Int, _ pieces: Int) -> String {
        "\(number(receivings)) \(receivings == 1 ? "recepción" : "recepciones") · \(number(pieces)) \(pieces == 1 ? "pza" : "pzas")"
    }

    private static func number(_ value: Int) -> String { value.formatted(.number.locale(Locale(identifier: "es_MX"))) }

    private static func share(_ cost: Decimal, of top: Decimal) -> Double {
        top > 0 ? NSDecimalNumber(decimal: cost / top).doubleValue : 0
    }

    private static func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}
