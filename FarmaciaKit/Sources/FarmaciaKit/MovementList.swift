import Foundation

/// Movimientos (board `Movimientos`): a product's receivings and adjustments, newest first, by month.
public struct Movement: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case receiving
        case adjustment(AdjustmentType)
    }

    public let id: String
    public let kind: Kind
    public let quantity: Int
    public let date: Date
    public let supplier: String?
    /// Decimal strings, as the API sends them.
    public let unitCost: String?
    public let totalCost: String?

    public init(id: String, kind: Kind, quantity: Int, date: Date, supplier: String? = nil, unitCost: String? = nil, totalCost: String? = nil) {
        self.id = id
        self.kind = kind
        self.quantity = quantity
        self.date = date
        self.supplier = supplier
        self.unitCost = unitCost
        self.totalCost = totalCost
    }

    public var title: String {
        switch kind {
        case .receiving: "Recepción"
        case .adjustment(let type): type.movementTitle
        }
    }

    public func meta(timeZone: TimeZone = .current) -> String {
        [supplier, DisplayDate.timestamp(date, timeZone: timeZone)].compactMap { $0 }.joined(separator: " · ")
    }

    public var quantityText: String {
        quantity == 0 ? "0" : (quantity > 0 ? "+" : "−") + "\(abs(quantity))"
    }

    /// "5 uds × $152.56 · $762.80", on receivings only.
    public func costLine(canViewCosts: Bool) -> String? {
        guard canViewCosts, kind == .receiving, let unitCost, let totalCost else { return nil }
        return "\(quantity) \(quantity == 1 ? "ud" : "uds") × \(ReportFormat.currency(unitCost)) · \(ReportFormat.currency(totalCost))"
    }
}

extension AdjustmentType {
    /// The movement's name on the boards; `displayName` stays the type's own name.
    public var movementTitle: String {
        switch self {
        case .expired: "Merma · Vencido"
        case .damage: "Merma · Dañado"
        case .theft: "Merma · Robo"
        case .writeOff: "Merma · Baja"
        case .countCorrection: "Conteo · diferencia"
        case .returnType: "Devolución de cliente"
        case .transferIn: "Traspaso recibido"
        case .transferOut: "Traspaso enviado"
        case .breakBulkOut: "Caja abierta"
        case .breakBulkIn: "Piezas de una caja abierta"
        case .autoSaleCover: "Cubierto por una venta"
        case .other: "Otro ajuste"
        case .openingCount, .found, .transitLoss, .unknown: displayName
        }
    }

    /// What a person wrote about the adjustment (reason, else note), without the codes the server writes there.
    public func note(reason: String?, notes: String?) -> String? {
        [reason, notes].lazy.compactMap { clean($0) }.first
    }

    /// The store a transfer went to, when the server wrote it.
    public func destination(reason: String?) -> String? {
        guard self == .transferOut, let reason, reason.hasPrefix(Self.sentTo) else { return nil }
        return String(reason.dropFirst(Self.sentTo.count))
    }

    private static let sentTo = "Transfer to "
    private static let openedBox = "Break bulk: "

    /// "Break bulk: 1 box(es) -> 20 loose units" as "1 caja → 20 piezas"; nil if the server writes it another way.
    private static func boxNote(_ text: String) -> String? {
        guard let m = text.wholeMatch(of: #/Break bulk: (\d+) box\(es\) -> (\d+) loose units/#), let boxes = Int(m.1), let units = Int(m.2) else { return nil }
        return "\(boxes) \(boxes == 1 ? "caja" : "cajas") → \(units) \(units == 1 ? "pieza" : "piezas")"
    }

    private func clean(_ text: String?) -> String? {
        let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let store = destination(reason: text) { return "A \(store)" }
        if text.hasPrefix(Self.openedBox) { return Self.boxNote(text) }
        // ponytail: the server's texts by prefix; drop this if it ever sends them apart from people's notes.
        let written = ["Transfer ", "Auto-covered ", "squareId=", "saleId="].contains { text.hasPrefix($0) }
        let repeatsTitle = text.caseInsensitiveCompare(displayName) == .orderedSame
        return text.isEmpty || written || repeatsTitle ? nil : text
    }
}

public struct MovementList: Equatable, Sendable {
    public enum Tab: String, CaseIterable, Identifiable, Sendable {
        case all = "Todos", receivings = "Recepciones", adjustments = "Ajustes"
        public var id: String { rawValue }
    }

    public struct Month: Identifiable, Equatable, Sendable {
        public let title: String
        public let items: [Movement]
        public var id: String { title }
    }

    /// Nil: that list couldn't load.
    public let receivings: [Movement]?
    public let adjustments: [Movement]?

    public init(receivings: [Movement]?, adjustments: [Movement]?) {
        self.receivings = receivings
        self.adjustments = adjustments
    }

    /// The most the API lists of one product's receivings, and of its adjustments.
    static let limit = 100

    /// Nil when part of it couldn't load: a partial number would be a lie. "100+" when a list was cut.
    public func count(_ tab: Tab) -> String? {
        let count: Int? = switch tab {
        case .all: receivings.flatMap { r in adjustments.map { r.count + $0.count } }
        case .receivings: receivings?.count
        case .adjustments: adjustments?.count
        }
        let isCut = (tab != .adjustments && receivings?.count ?? 0 >= Self.limit) || (tab != .receivings && adjustments?.count ?? 0 >= Self.limit)
        return count.map { "\($0)\(isCut ? "+" : "")" }
    }

    public func months(_ tab: Tab, timeZone: TimeZone = .current) -> [Month] {
        var months: [Month] = []
        for item in items(tab).sorted(by: { $0.date > $1.date }) {
            let title = DisplayDate.month(item.date, timeZone: timeZone)
            if let last = months.last, last.title == title {
                months[months.count - 1] = Month(title: title, items: last.items + [item])
            } else {
                months.append(Month(title: title, items: [item]))
            }
        }
        return months
    }

    /// What couldn't load. Nil when both did.
    public var failure: String? {
        switch (receivings == nil, adjustments == nil) {
        case (true, true): "No se pudieron cargar los movimientos."
        case (true, false): Self.receivingsFailure
        case (false, true): Self.adjustmentsFailure
        case (false, false): nil
        }
    }

    private static let receivingsFailure = "No se pudieron cargar las recepciones."
    private static let adjustmentsFailure = "No se pudieron cargar los ajustes."

    /// What couldn't load, or that there's nothing yet. Shown along with the rows that did load.
    public func message(_ tab: Tab) -> String? {
        switch tab {
        case .all: if let failure { return failure }
        case .receivings: if receivings == nil { return Self.receivingsFailure }
        case .adjustments: if adjustments == nil { return Self.adjustmentsFailure }
        }
        guard items(tab).isEmpty else { return nil }
        switch tab {
        case .all: return "Sin movimientos aún"
        case .receivings: return "Sin recepciones aún"
        case .adjustments: return "Sin ajustes aún"
        }
    }

    private func items(_ tab: Tab) -> [Movement] {
        switch tab {
        case .all: (receivings ?? []) + (adjustments ?? [])
        case .receivings: receivings ?? []
        case .adjustments: adjustments ?? []
        }
    }
}
