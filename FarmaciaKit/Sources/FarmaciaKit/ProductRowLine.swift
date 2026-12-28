import Foundation

// MARK: - Product Row Line
//
// The two lines a Productos row adds when a chip (or the row's own worst state) is on:
// a big headline on the right ("3 uds vencidas", "5 d en cero") and a context line under
// the name ("$123.00 a costo · no vendibles"). Port of `headline()` / `context()` in the
// board `docs/design/boards/Productos.dc.html`. A cashier never gets cost: the lines that
// would show it say the same thing without money.

/// The states a row can be in, one per chip. Pausados only has a context line.
public enum ProductRowState: Sendable, Equatable, CaseIterable {
    case vencidos, porVencer, sinExistencia, stockBajo, sinVenta, margenBajo, pausados
}

/// What the row line needs, already worked out from the product row, its `stockAlert`
/// and its expiring lots (`GET /inventory/aging/expiring`).
public struct ProductRowFacts: Sendable, Equatable {
    public var stock: Int
    public var price: Double
    public var cost: Double?
    public var expiredUnits: Int
    /// What the expired lots cost, lot by lot; nil without lot costs (then units × the average cost).
    public var expiredCost: Double?
    public var soonDays: Int?
    public var soonUnits: Int
    public var daysAtZero: Int?
    /// False for a slow mover that sits at 0: the server doesn't alert it.
    public var alertsWhenOut: Bool
    public var lostSales: Double?
    public var lostUnits: Double?
    public var coverDays: Int?
    /// "Normalmente tienes N"; the API doesn't send it yet (nil → the cover-days wording).
    public var typicalStock: Int?
    public var daysIdle: Int?
    public var marginPercent: Int?
    public var pauseReason: String?

    public init(
        stock: Int, price: Double, cost: Double?, expiredUnits: Int = 0, expiredCost: Double? = nil, soonDays: Int? = nil, soonUnits: Int = 0,
        daysAtZero: Int? = nil, alertsWhenOut: Bool = true, lostSales: Double? = nil, lostUnits: Double? = nil,
        coverDays: Int? = nil, typicalStock: Int? = nil, daysIdle: Int? = nil, marginPercent: Int? = nil,
        pauseReason: String? = nil
    ) {
        self.stock = stock
        self.price = price
        self.cost = cost
        self.expiredUnits = expiredUnits
        self.expiredCost = expiredCost
        self.soonDays = soonDays
        self.soonUnits = soonUnits
        self.daysAtZero = daysAtZero
        self.alertsWhenOut = alertsWhenOut
        self.lostSales = lostSales
        self.lostUnits = lostUnits
        self.coverDays = coverDays
        self.typicalStock = typicalStock
        self.daysIdle = daysIdle
        self.marginPercent = marginPercent
        self.pauseReason = pauseReason
    }
}

public struct RowHeadline: Sendable, Equatable {
    /// "pedir" before the figure.
    public let pre: String
    public let big: String
    public let unit: String
    public let tone: Tone

    public init(pre: String = "", big: String, unit: String, tone: Tone) {
        self.pre = pre
        self.big = big
        self.unit = unit
        self.tone = tone
    }
}

public struct RowContext: Sendable, Equatable {
    public let text: String
    public let tone: Tone

    public init(text: String, tone: Tone) {
        self.text = text
        self.tone = tone
    }
}

public enum ProductRowLine {
    /// The big figure on the right; the price when no state applies.
    public static func headline(_ state: ProductRowState?, _ f: ProductRowFacts) -> RowHeadline {
        switch state {
        case .vencidos:
            return .init(big: "\(f.expiredUnits)", unit: f.expiredUnits == 1 ? "ud vencida" : "uds vencidas", tone: .critical)
        case .porVencer:
            return .init(big: "\(f.soonUnits)", unit: f.soonUnits == 1 ? "ud por vencer" : "uds por vencer", tone: .caution)
        case .sinExistencia:
            return .init(big: "\(f.daysAtZero ?? 0)", unit: "d en cero", tone: f.alertsWhenOut ? .critical : .neutral)
        case .stockBajo:
            let days = f.coverDays ?? 0
            return .init(big: "\(days)", unit: days == 1 ? "día de venta" : "días de venta", tone: .caution)
        case .sinVenta:
            return .init(big: "\(f.daysIdle ?? 0)", unit: "d sin venta", tone: .caution)
        case .margenBajo:
            return .init(big: "\(f.marginPercent ?? 0)%", unit: "", tone: .caution)
        case .pausados, nil:
            return .init(big: ReportFormat.currency(f.price), unit: "", tone: .neutral)
        }
    }

    /// The line under the name; nil when the row has no state.
    public static func context(_ state: ProductRowState?, _ f: ProductRowFacts, canViewCosts: Bool, now: Date = Date()) -> RowContext? {
        switch state {
        case .vencidos:
            if canViewCosts, let total = f.expiredCost ?? f.cost.map({ Double(f.expiredUnits) * $0 }) {
                return .init(text: "\(ReportFormat.currency(total)) a costo · no vendibles", tone: .critical)
            }
            return .init(text: "No vendibles · regístralos como merma", tone: .critical)
        case .porVencer:
            return .init(text: Expiry.capitalized(Expiry.when(daysUntil: f.soonDays ?? 0, now: now, plural: f.soonUnits != 1)), tone: .caution)
        case .sinExistencia:
            guard f.alertsWhenOut, let lost = f.lostSales else {
                return .init(text: "Se vende poco · no alerta", tone: .neutral)
            }
            let approx = max(1, Int((f.lostUnits ?? 0).rounded()))
            return .init(text: "Venta perdida \(ReportFormat.currency(lost)) · ≈\(units(approx))", tone: .critical)
        case .stockBajo:
            if let typical = f.typicalStock {
                return .init(text: "Quedan \(f.stock) · normalmente tienes \(typical)", tone: .caution)
            }
            let days = f.coverDays ?? 0
            return .init(text: "Quedan \(f.stock) · alcanza para ~\(days) \(days == 1 ? "día" : "días")", tone: .caution)
        case .sinVenta:
            if canViewCosts, let cost = f.cost {
                return .init(text: "\(ReportFormat.currency(Double(f.stock) * cost)) detenido a costo", tone: .caution)
            }
            return .init(text: "\(units(f.stock)) sin moverse", tone: .caution)
        case .margenBajo:
            guard let cost = f.cost else { return nil }
            return .init(text: "Costo \(ReportFormat.currency(cost)) · precio \(ReportFormat.currency(f.price))", tone: .caution)
        case .pausados:
            return .init(text: "Pausado · \(f.pauseReason ?? "sin motivo")", tone: .neutral)
        case nil:
            return nil
        }
    }

    private static func units(_ n: Int) -> String { n == 1 ? "1 ud" : "\(n) uds" }
}

// MARK: - Top state and rail

extension ProductRowState {
    /// With no chip, the one state a row shows: the board's order (vencidos first). Margin is for roles
    /// that see cost; a slow mover at 0 doesn't alert, so it isn't a state.
    public static func top(active: Set<ProductRowState>, alertsWhenOut: Bool, canViewCosts: Bool) -> ProductRowState? {
        let order: [ProductRowState] = [.vencidos, .pausados, .sinExistencia, .porVencer, .stockBajo, .sinVenta, .margenBajo]
        return order.first { state in
            guard active.contains(state) else { return false }
            if state == .margenBajo { return canViewCosts }
            if state == .sinExistencia { return alertsWhenOut }
            return true
        }
    }

    /// The left rail: only the urgent states get one.
    public var rail: Tone? {
        switch self {
        case .vencidos, .sinExistencia: .critical
        case .porVencer, .stockBajo: .caution
        case .sinVenta, .margenBajo, .pausados: nil
        }
    }
}

// MARK: - Branch stock line

public struct BranchStock: Sendable, Equatable {
    public let shortName: String
    public let quantity: Int
    /// By that store's own alert (out → critical, low → caution), neutral otherwise.
    public let tone: Tone

    public init(shortName: String, quantity: Int, tone: Tone = .neutral) {
        self.shortName = shortName
        self.quantity = quantity
        self.tone = tone
    }
}

/// "Oriente 6 · Lolita 0": this store first, then the others; past two stores the rest collapse to "otras N".
public enum BranchStockLine {
    public struct Part: Sendable, Equatable {
        public let text: String
        public let tone: Tone
        /// This store's own figure reads stronger than the others.
        public let strong: Bool
    }

    public static func parts(current: BranchStock, others: [BranchStock]) -> [Part] {
        var parts = [Part(text: "\(current.shortName) \(current.quantity)", tone: current.tone, strong: true)]
        if others.count <= 1 {
            parts += others.map { Part(text: " · \($0.shortName) \($0.quantity)", tone: $0.tone, strong: false) }
        } else {
            parts.append(Part(text: " · otras \(others.reduce(0) { $0 + $1.quantity })", tone: .neutral, strong: false))
        }
        return parts
    }
}

// MARK: - State for a chip

extension ProductRowState {
    /// The state a row shows while a chip is on; nil for no chip or a chip without a row line (Todos, In Stock,
    /// Archivados). The server decides who is in the list, so a row missing the chip's own state still gets it.
    public static func shown(for filter: ProductFilter?, active: Set<ProductRowState>) -> ProductRowState? {
        switch filter {
        case .outOfStock: .sinExistencia
        case .lowStock: .stockBajo
        case .lowMargin: .margenBajo
        case .paused: .pausados
        case .atRisk: .sinVenta
        case .expired: .vencidos
        case .expiringSoon: active.contains(.vencidos) ? .vencidos : .porVencer
        case .all, .inStock, .archived, nil: nil
        }
    }
}

// MARK: - All of a row's lines

/// What a row prints when it has a state: the board's right column (headline, price, cost), the line under the
/// name, and the left rail.
public struct RowLines: Sendable, Equatable {
    public let headline: RowHeadline
    public let context: RowContext?
    public let rail: Tone?
    public let price: String
    /// "costo $41.00", only for roles that see cost.
    public let costNote: String?

    public init(headline: RowHeadline, context: RowContext?, rail: Tone?, price: String, costNote: String?) {
        self.headline = headline
        self.context = context
        self.rail = rail
        self.price = price
        self.costNote = costNote
    }
}

extension ProductRowLine {
    public static func lines(_ state: ProductRowState?, _ f: ProductRowFacts, canViewCosts: Bool) -> RowLines? {
        guard let state else { return nil }
        return RowLines(
            headline: headline(state, f),
            context: context(state, f, canViewCosts: canViewCosts),
            rail: headline(state, f).tone == .neutral ? nil : state.rail,
            price: ReportFormat.currency(f.price),
            costNote: canViewCosts ? f.cost.map { "costo \(ReportFormat.currency($0))" } : nil)
    }
}
