import Foundation

// MARK: - Por pedir
//
// GET /inventory/purchase-needs (owner/manager): what each alerting product is short of, most urgent first.
// A store that orders sees its own need plus what it buys for others; one that buys through another sees
// what that store sends and what it orders for it.

public struct PurchaseNeedsResponse: Decodable, Sendable {
    public let data: PurchaseNeeds
}

public struct PurchaseNeeds: Decodable, Equatable, Sendable {
    /// Set when this store buys through another one.
    public let receivingLocationId: String?
    /// The stores that buy through this one: their alerts are in the list too.
    public let suppliesLocationIds: [String]
    public let rows: [Row]

    public struct ForStore: Decodable, Equatable, Sendable {
        public let locationId: String
        public let toOrder: Int
    }

    /// Who it's bought from and what they charge: the preferred supplier, or the last one it came from.
    public struct Supplier: Decodable, Equatable, Sendable {
        public let id: String
        public let name: String
        /// Nil when none is on record: unknown, not free.
        public let cost: Double?
    }

    public struct Row: Decodable, Equatable, Sendable {
        public let productId: String
        public let name: String
        public let level: StockAlert.Level
        public let needHere: Int
        public let forOthers: [ForStore]
        public let toOrder: Int
        public let receivingSends: Int
        public let receivingOrders: Int
        /// Nil when it has none, or from a server that doesn't send it.
        public let supplier: Supplier?

        private enum CodingKeys: String, CodingKey {
            case product, level, needHere, forOthers, toOrderTotal, receivingSends, receivingOrders, supplier
        }
        private struct Item: Decodable { let id: String; let name: String }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let product = try c.decode(Item.self, forKey: .product)
            productId = product.id
            name = product.name
            level = StockAlert.Level(rawValue: try c.decode(String.self, forKey: .level)) ?? .none
            needHere = try c.decodeIfPresent(Int.self, forKey: .needHere) ?? 0
            forOthers = (try c.decodeIfPresent([ForStore].self, forKey: .forOthers) ?? []).filter { $0.toOrder > 0 }
            toOrder = try c.decodeIfPresent(Int.self, forKey: .toOrderTotal) ?? 0
            receivingSends = try c.decodeIfPresent(Int.self, forKey: .receivingSends) ?? 0
            receivingOrders = try c.decodeIfPresent(Int.self, forKey: .receivingOrders) ?? 0
            supplier = try c.decodeIfPresent(Supplier.self, forKey: .supplier)
        }

        /// False when what's missing is already on its way.
        public var isNeeded: Bool { toOrder > 0 || receivingSends > 0 || receivingOrders > 0 }

        /// The figure on the right; the stock when there's nothing to order, nil when that isn't known either.
        public func headline(receivingStore: String?, stock: Int?) -> RowHeadline? {
            func line(_ pre: String, _ n: Int, _ tone: Tone) -> RowHeadline {
                RowHeadline(pre: pre, big: "\(n)", unit: n == 1 ? "ud" : "uds", tone: tone)
            }
            let store = receivingStore ?? "La otra sucursal"
            if toOrder > 0 { return line("pedir", toOrder, .caution) }
            if receivingSends > 0 { return line("\(store) envía", receivingSends, .neutral) }
            if receivingOrders > 0 { return line("\(store) pide", receivingOrders, .neutral) }
            return stock.map { line("", $0, .neutral) }
        }
    }
}

/// A need with what the app knows of its product at this store.
public struct PurchaseEntry: Identifiable, Equatable, Sendable {
    public let row: PurchaseNeeds.Row
    public let stock: Int?
    /// Units sold a day.
    public let rate: Double?
    /// Barcodes, SKU and its other names.
    public let codes: [String]
    /// Out here even with units on hand (expired ones can't be sold).
    public let isOutHere: Bool

    public init(row: PurchaseNeeds.Row, stock: Int?, rate: Double?, codes: [String], isOutHere: Bool = false) {
        self.row = row
        self.stock = stock
        self.rate = rate
        self.codes = codes
        self.isOutHere = isOutHere
    }

    public var id: String { row.productId }

    var daysLeft: Double? {
        guard let stock else { return nil }
        if stock <= 0 || isOutHere { return 0 }
        guard let rate, rate > 0 else { return nil }
        return Double(stock) / rate
    }

    /// "Sin stock · 4 para aquí + 2 para Lolita"
    public func context(receivingStore: String? = nil, storeName: (String) -> String) -> String {
        var parts: [String] = []
        if let daysLeft { parts.append(daysLeft == 0 ? "Sin stock" : "Alcanza \(Int(daysLeft.rounded())) d") }
        if !row.forOthers.isEmpty {
            let here = row.needHere > 0 ? ["\(row.needHere) para aquí"] : []
            parts.append((here + row.forOthers.map { "\($0.toOrder) para \(storeName($0.locationId))" }).joined(separator: " + "))
        }
        // The headline already says what it sends.
        if row.receivingSends > 0, row.receivingOrders > 0 { parts.append("\(receivingStore ?? "La otra sucursal") pide \(row.receivingOrders) más") }
        if let supplier = row.supplier { parts.append(supplier.name) }
        return parts.joined(separator: " · ")
    }
}

public enum PurchaseChip: CaseIterable, Sendable {
    case needed, out, low

    public var label: String {
        switch self {
        case .needed: "Por pedir"
        case .out: "Sin stock"
        case .low: "Stock bajo"
        }
    }

    public var tone: Tone {
        switch self {
        case .needed: .neutral
        case .out: .critical
        case .low: .caution
        }
    }

    public func includes(_ row: PurchaseNeeds.Row) -> Bool {
        switch self {
        case .needed: row.isNeeded
        case .out: row.level == .out
        case .low: row.level == .low
        }
    }
}

public enum PurchaseSort: String, CaseIterable, Sendable {
    case urgent, daysLeft, bestSellers

    public var label: String {
        switch self {
        case .urgent: "Más urgente primero"
        case .daysLeft: "Menos días de venta"
        case .bestSellers: "Más vendidos"
        }
    }

    /// Ties, and products with no data (last), keep the server's order.
    public func sorted(_ entries: [PurchaseEntry]) -> [PurchaseEntry] {
        let key: (PurchaseEntry) -> Double
        switch self {
        case .urgent: return entries
        case .daysLeft: key = { $0.daysLeft ?? .infinity }
        case .bestSellers: key = { -($0.rate ?? 0) }
        }
        return entries.enumerated().sorted { (key($0.element), $0.offset) < (key($1.element), $1.offset) }.map(\.element)
    }
}

public enum PurchaseList {
    /// Every word in the name, or digits inside a code. `supplierId` nil: any supplier.
    public static func filter(_ entries: [PurchaseEntry], search: String, supplierId: String?) -> [PurchaseEntry] {
        func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_MX")) }
        let words = fold(search).split(whereSeparator: \.isWhitespace)
        return entries.filter { entry in
            if let supplierId, entry.row.supplier?.id != supplierId { return false }
            let name = fold(entry.row.name)
            return words.allSatisfy { word in name.contains(word) || entry.codes.contains { fold($0).contains(word) } }
        }
    }

    public struct SupplierOption: Identifiable, Equatable, Sendable {
        public let id: String
        public let name: String
        /// How many products it has to sell us now.
        public let products: Int
    }

    public static func suppliers(in entries: [PurchaseEntry]) -> [SupplierOption] {
        Dictionary(grouping: entries.filter(\.row.isNeeded).compactMap(\.row.supplier), by: \.id)
            .map { SupplierOption(id: $0, name: $1[0].name, products: $1.count) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public struct Cost: Equatable, Sendable {
        public let total: Decimal
        /// The part bought for each other store.
        public let others: [String: Decimal]
        /// Products to order whose cost isn't known: the total leaves them out, and must say so.
        public let missing: Int
    }

    /// Nil when nothing is ordered here or no cost is known.
    public static func cost(of entries: [PurchaseEntry]) -> Cost? {
        let ordered = entries.filter { $0.row.toOrder > 0 }
        var total: Decimal = 0
        var others: [String: Decimal] = [:]
        var missing = 0
        for entry in ordered {
            guard let cost = entry.row.supplier?.cost, cost > 0, let unit = Decimal(string: "\(cost)") else { missing += 1; continue }
            total += unit * Decimal(entry.row.toOrder)
            for other in entry.row.forOthers { others[other.locationId, default: 0] += unit * Decimal(other.toOrder) }
        }
        return missing == ordered.count ? nil : Cost(total: total, others: others, missing: missing)
    }
}
