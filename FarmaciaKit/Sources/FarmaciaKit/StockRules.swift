import Foundation

// MARK: - Store rules (Ajustes)
//
// Board Ajustes, "Reglas de {sucursal}": GET and PATCH /inventory/stock-alert-settings. The owner changes them,
// the manager reads them. Limits are the server's.

public enum StockRule: String, CaseIterable, Sendable {
    case coverDays, noSalesMinDays, windowDays, lowMarginPct

    public var label: String {
        switch self {
        case .coverDays: "Días que debe alcanzar"
        case .noSalesMinDays: "Sugerir pausar si no se vende en"
        case .windowDays: "Ventas con las que se calcula"
        case .lowMarginPct: "Margen bajo si ganan menos de"
        }
    }

    var range: ClosedRange<Int> {
        switch self {
        case .coverDays: 1...120
        case .noSalesMinDays: 30...730
        case .windowDays: 28...365
        case .lowMarginPct: 1...60
        }
    }

    var step: Int {
        switch self {
        case .coverDays, .lowMarginPct: 1
        case .noSalesMinDays: 30
        case .windowDays: 7
        }
    }

    public func text(_ value: Int) -> String { self == .lowMarginPct ? "\(value)%" : "\(value)" }

    public func hint(_ value: Int) -> String {
        switch self {
        case .coverDays: "Por pedir y Para traspasar buscan tener \(value == 1 ? "1 día" : "\(value) días") de venta en anaquel."
        case .noSalesMinDays: "Solo productos en cero que no se han vendido en \(value) días."
        case .windowDays: "La venta diaria sale de los últimos \(value) días."
        case .lowMarginPct: "Del precio de venta. Marca el producto en Alertas › Margen bajo y en su detalle."
        }
    }

    func effect(from old: Int, to new: Int) -> String {
        let more = new > old
        let what = switch self {
        case .coverDays:
            "Con \(new == 1 ? "1 día" : "\(new) días") " + (more ? "se pide y se traspasa más de cada producto, y alertan antes. Más dinero en anaquel."
                                                               : "se pide menos y alertan más tarde. Riesgo de quedarse sin.")
        case .noSalesMinDays: "Con \(new) días habrá \(more ? "menos" : "más") sugerencias para pausar."
        case .windowDays:
            more ? "Más largo: más estable, pero tarda en notar cambios de temporada." : "Más corto: reacciona rápido a cambios, pero un mal mes pesa más."
        case .lowMarginPct: "Con \(new)% se marcan \(more ? "más productos como margen bajo" : "menos productos")."
        }
        let unit = self == .lowMarginPct ? "" : old == 1 ? " día" : " días"
        return "Antes \(text(old))\(unit). \(what)"
    }
}

public struct StockRules: Decodable, Equatable, Sendable {
    public struct Review: Decodable, Equatable, Sendable {
        public struct Person: Decodable, Equatable, Sendable { public let name: String }
        public let by: Person?
    }

    private let coverDays: Int
    private let noSalesMinDays: Int
    private let windowDays: Int
    private let lowMarginPct: Int
    private let receivingLocationId: String?
    private let suppliesLocationIds: [String]
    /// Who confirmed who receives from the suppliers; nil until someone does.
    public let receivingReviewed: Review?

    public subscript(rule: StockRule) -> Int {
        switch rule {
        case .coverDays: coverDays
        case .noSalesMinDays: noSalesMinDays
        case .windowDays: windowDays
        case .lowMarginPct: lowMarginPct
        }
    }

    /// For the manager, who can't read the whole plan (`ReceivingPlan`).
    public func receivingTitle(storeName: String) -> String {
        if receivingLocationId != nil { return "Otra sucursal recibe para \(storeName)" }
        guard !suppliesLocationIds.isEmpty else { return "Cada sucursal compra lo suyo" }
        return "\(storeName) recibe para \(suppliesLocationIds.count > 1 ? "todas" : "las dos")"
    }
}

/// What the owner has changed and not saved yet.
public struct StockRulesDraft: Equatable, Sendable {
    public private(set) var saved: StockRules
    private var edited: [StockRule: Int] = [:]

    public init(_ saved: StockRules) { self.saved = saved }

    public func value(_ rule: StockRule) -> Int { edited[rule] ?? saved[rule] }

    public mutating func step(_ rule: StockRule, up: Bool) { edited[rule] = next(rule, up: up) }

    public func canStep(_ rule: StockRule, up: Bool) -> Bool { next(rule, up: up) != value(rule) }

    private func next(_ rule: StockRule, up: Bool) -> Int {
        let value = value(rule), saved = saved[rule]
        let next = value + (up ? rule.step : -rule.step)
        // Coming back from a limit the steps no longer line up: stop at the saved value on the way.
        if (value < saved && next > saved) || (value > saved && next < saved) { return saved }
        return up ? max(value, min(next, rule.range.upperBound)) : min(value, max(next, rule.range.lowerBound))
    }

    /// The PATCH's fields: only what changed.
    public var changes: [String: Int] {
        Dictionary(uniqueKeysWithValues: edited.filter { $0.value != saved[$0.key] }.map { ($0.key.rawValue, $0.value) })
    }

    public var hasChanges: Bool { !changes.isEmpty }

    public func effect(_ rule: StockRule) -> String? {
        let old = saved[rule], new = value(rule)
        return old == new ? nil : rule.effect(from: old, to: new)
    }

    /// What the server has now, under the edits.
    public mutating func refresh(_ rules: StockRules) {
        edited = edited.filter { $0.value != saved[$0.key] } // put back as it was: not a change
        saved = rules
    }

    public mutating func discard() { edited = [:] }
}
