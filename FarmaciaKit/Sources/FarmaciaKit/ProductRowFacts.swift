import Foundation

// MARK: - Product Row Facts
//
// Turns what Productos already has for a row (stock, price, cost, the row's `stockAlert`, and the
// product's expiring lots from GET /inventory/aging/expiring) into the figures `ProductRowLine`
// prints and the set of states the row is in. Rules follow the board's `items` map in
// `docs/design/boards/Productos.dc.html`.

/// One lot, the part of `ExpiringBatchInfo` a row needs.
public struct RowLot: Sendable, Equatable {
    public let quantity: Int
    public let unitCost: Double?
    public let daysUntilExpiry: Int
    public let isExpired: Bool

    public init(quantity: Int, unitCost: Double?, daysUntilExpiry: Int, isExpired: Bool) {
        self.quantity = quantity
        self.unitCost = unitCost
        self.daysUntilExpiry = daysUntilExpiry
        self.isExpired = isExpired
    }
}

public struct ProductRowInput: Sendable {
    public var stock: Int
    public var price: Double
    public var cost: Double?
    public var alert: StockAlert?
    public var lots: [RowLot]
    public var now: Date
    /// The store's low-margin limit in percent (Ajustes; the board uses 20).
    public var lowMarginPercent: Int
    /// The boxes behind a suelto (`StockLevel.boxes`).
    public var boxes: Int?

    public init(stock: Int, price: Double, cost: Double?, alert: StockAlert?, lots: [RowLot], now: Date, lowMarginPercent: Int = 20,
                boxes: Int? = nil) {
        self.stock = stock
        self.price = price
        self.cost = cost
        self.alert = alert
        self.lots = lots
        self.now = now
        self.lowMarginPercent = lowMarginPercent
        self.boxes = boxes
    }
}

public struct ProductRowBuild: Sendable, Equatable {
    public let facts: ProductRowFacts
    public let active: Set<ProductRowState>
}

public enum ProductRowFactsBuilder {
    /// "Por vencer" is the next 60 days (the board's chip text).
    public static let soonWindowDays = 60
    /// "Sin venta" is 90 days or more with stock.
    public static let idleDays = 90

    public static func build(_ input: ProductRowInput) -> ProductRowBuild {
        let alert = input.alert
        let paused = alert?.paused ?? false

        let expired = input.lots.filter(\.isExpired)
        let expiredUnits = expired.reduce(0) { $0 + $1.quantity }
        let costs = expired.map { lot in lot.unitCost.map { $0 * Double(lot.quantity) } }
        let expiredCost = !expired.isEmpty && !costs.contains(where: { $0 == nil }) ? costs.compactMap { $0 }.reduce(0, +) : nil

        let upcoming = input.lots.filter { !$0.isExpired && $0.daysUntilExpiry <= soonWindowDays }
        let soonDays = upcoming.map(\.daysUntilExpiry).min()
        let soonUnits = upcoming.filter { $0.daysUntilExpiry == soonDays }.reduce(0) { $0 + $1.quantity }

        let isOut = input.stock <= 0 && !paused && (input.boxes ?? 0) <= 0
        let alerts = alert?.level == .out
        let daysAtZero = isOut ? alert?.zeroSince.map { days(from: $0, to: input.now) } : nil
        let rate = alert?.rate ?? 0
        var lostUnits: Double?
        var lostSales: Double?
        if isOut, alerts, let daysAtZero {
            lostUnits = rate * Double(daysAtZero)
            lostSales = (lostUnits ?? 0) * input.price
        }

        let coverDays = rate > 0 ? Int((Double(input.stock) / rate).rounded()) : nil
        let idle = input.stock > 0 && !paused ? alert?.lastSoldAt.map { days(from: $0, to: input.now) } : nil
        let margin = input.cost.flatMap { cost in
            input.price > 0 ? Int(((input.price - cost) / input.price * 100).rounded()) : nil
        }

        var active = Set<ProductRowState>()
        if expiredUnits > 0 { active.insert(.vencidos) }
        if soonUnits > 0 { active.insert(.porVencer) }
        if isOut { active.insert(.sinExistencia) }
        if !paused, alert?.level == .low { active.insert(.stockBajo) }
        if let idle, idle >= idleDays { active.insert(.sinVenta) }
        if let margin, margin < input.lowMarginPercent { active.insert(.margenBajo) }
        if paused { active.insert(.pausados) }

        let facts = ProductRowFacts(
            stock: input.stock, price: input.price, cost: input.cost,
            expiredUnits: expiredUnits, expiredCost: expiredCost, soonDays: soonDays, soonUnits: soonUnits,
            daysAtZero: daysAtZero, alertsWhenOut: alerts, lostSales: lostSales, lostUnits: lostUnits,
            coverDays: coverDays, typicalStock: alert?.typicalOnHand, daysIdle: idle, marginPercent: margin,
            pauseReason: paused ? alert?.pauseReason?.label : nil)
        return ProductRowBuild(facts: facts, active: active)
    }

    private static func days(from date: Date, to now: Date) -> Int {
        max(0, Int(now.timeIntervalSince(date) / 86_400))
    }
}
