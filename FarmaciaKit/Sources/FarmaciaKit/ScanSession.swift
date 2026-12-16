import Foundation

/// What one run of the scanner has saved so far, in one mode and one store (the Escanear board's session bar,
/// summary and undo). Every line is already saved on the server; this is the running tally, nothing is sent from it.
/// The mode is fixed by where the scanner opened, so there is no mode switch to guard.
public struct ScanSession: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// nil: no supplier was named for the run (each product's preferred one, or none).
        case receive(supplier: String?)
        case count
    }

    public struct Item: Equatable, Identifiable, Sendable {
        /// One per line: a receiving queued offline has no receiving id, and two can be for the same product.
        public let id: UUID
        public let productId: String
        public let name: String
        /// Units received, or units counted.
        public let quantity: Int
        /// Stock before: what was on hand when received, or what the system said when counted.
        public let before: Int?
        public let unitCost: Double?
        /// A selling price changed while receiving.
        public let newPrice: Double?
        /// The receiving the server made: what "Deshacer" sends.
        public let receivingId: String?
        /// When the server saved it: the clock for the undo window.
        public let receivedAt: Date?

        public init(productId: String, name: String, quantity: Int, before: Int?, unitCost: Double?, newPrice: Double?,
                    receivingId: String?, receivedAt: Date? = nil) {
            self.id = UUID()
            self.receivedAt = receivedAt
            self.productId = productId
            self.name = name
            self.quantity = quantity
            self.before = before
            self.unitCost = unitCost
            self.newPrice = newPrice
            self.receivingId = receivingId
        }

        /// A saved receiving, as the form hands it back.
        public init(productId: String, name: String, received line: ReceivedLine) {
            self.init(productId: productId, name: name, quantity: line.quantity, before: line.before, unitCost: line.unitCost,
                      newPrice: line.newPrice, receivingId: line.receivingId, receivedAt: line.receivedAt)
        }

        /// "Deshacer" is offered for a receiving the server knows (not one queued offline) and inside its hour.
        public func canUndo(now: Date = Date()) -> Bool {
            guard receivingId != nil, let receivedAt else { return false }
            return ReceivingReversalOutcome.isOffered(receivedAt: receivedAt, now: now)
        }

        /// The toast's first line: "Aspirina · +10", "Aspirina · −2"; nil for a count that matched (nothing to say).
        public func toastTitle(mode: ScanMode) -> String? {
            if mode == .count {
                guard before != nil else { return "\(name) · contados \(quantity)" }
                return difference == 0 ? nil : "\(name) · \(differenceText)"
            }
            return "\(name) · +\(quantity)"
        }

        /// The toast's second line: where it was saved and what the stock became.
        public func toastDetail(mode: ScanMode, store: String) -> String {
            if mode == .count {
                guard let before else { return "Conteo guardado en \(store)" }
                return "Conteo guardado en \(store) · \(before) → \(quantity) uds"
            }
            var text = "Guardado en \(store) · \(before ?? 0) → \((before ?? 0) + quantity) uds"
            if let newPrice { text += " · precio \(ReportFormat.currency(newPrice))" }
            return text
        }

        /// Counted minus system; nil without the system figure.
        public var difference: Int? { before.map { quantity - $0 } }

        /// "−2", "+1" or "=" for a count line.
        public var differenceText: String {
            switch difference ?? 0 {
            case 0: "="
            case let d where d > 0: "+\(d)"
            case let d: "−\(abs(d))"
            }
        }

        /// The summary line under the name; costs only for who may see them.
        public func detail(canSeeCosts: Bool, mode: ScanMode) -> String {
            if mode == .count {
                return "sistema \(before ?? 0) · contado \(quantity)"
            }
            var parts = ["\(before ?? 0) → \((before ?? 0) + quantity) uds"]
            if canSeeCosts, let unitCost { parts.append("\(ReportFormat.currency(unitCost)) c/u") }
            if let newPrice { parts.append("precio \(ReportFormat.currency(newPrice))") }
            return parts.joined(separator: " · ")
        }
    }

    public let kind: Kind
    public let store: String
    public private(set) var items: [Item] = []

    public init(kind: Kind, store: String) {
        self.kind = kind
        self.store = store
    }

    public var isEmpty: Bool { items.isEmpty }

    /// The run's session for the next save: the same one while mode, supplier and store hold, else a fresh one
    /// (what was saved stays saved; only the tally restarts).
    public static func continuing(_ session: ScanSession?, kind: Kind, store: String) -> ScanSession {
        if let session, session.kind == kind, session.store == store { return session }
        return ScanSession(kind: kind, store: store)
    }

    /// A count keeps one line per product (a recount replaces it); a reception keeps every lot.
    public mutating func add(_ item: Item) {
        if kind == .count { items.removeAll { $0.productId == item.productId } }
        items.append(item)
    }

    /// "Deshacer": the server reversed that receiving.
    public mutating func remove(receivingId: String) {
        items.removeAll { $0.receivingId == receivingId }
    }

    public var units: Int { items.reduce(0) { $0 + $1.quantity } }

    public var spend: Double { items.reduce(0) { $0 + Double($1.quantity) * ($1.unitCost ?? 0) } }

    /// Count lines that differ from the system.
    public var differences: Int { items.filter { ($0.difference ?? 0) != 0 }.count }

    /// What the differences are worth at cost: negative when units are missing.
    public var differenceValue: Double { items.reduce(0) { $0 + Double($1.difference ?? 0) * ($1.unitCost ?? 0) } }

    public var title: String {
        switch kind {
        case .receive(let supplier?): "Recepción de \(supplier) · \(store)"
        case .receive(nil): "Recepción · \(store)"
        case .count: "Conteo en \(store)"
        }
    }

    public var subtitle: String {
        switch kind {
        case .receive: "\(items.count == 1 ? "1 producto" : "\(items.count) productos") · \(Self.units(units))"
        case .count: "\(items.count) contados · \(differences) con diferencia"
        }
    }

    /// The figure at the right of the session bar.
    public func figure(canSeeCosts: Bool) -> String {
        switch kind {
        case .receive:
            return canSeeCosts ? ReportFormat.currency(spend) : Self.units(units)
        case .count:
            guard differences > 0 else { return "sin diferencias" }
            guard canSeeCosts else { return "\(differences) dif." }
            return (differenceValue < 0 ? "−" : "+") + ReportFormat.currency(abs(differenceValue))
        }
    }

    /// The summary's totals; costs only for who may see them.
    public func totals(canSeeCosts: Bool) -> [(label: String, value: String)] {
        switch kind {
        case .receive:
            var rows = [("Productos", "\(items.count)"), ("Unidades", "\(units)"),
                        ("Precios cambiados", "\(items.filter { $0.newPrice != nil }.count)")]
            if canSeeCosts { rows.append(("Total a costo", ReportFormat.currency(spend))) }
            return rows
        case .count:
            var rows = [("Contados", "\(items.count)"), ("Con diferencia", "\(differences)")]
            if canSeeCosts {
                rows.append(("Diferencia a costo", (differenceValue < 0 ? "−" : differenceValue > 0 ? "+" : "") + ReportFormat.currency(abs(differenceValue))))
            }
            return rows
        }
    }

    /// The summary's own header (the store goes in the subtitle, not the title).
    public var summaryTitle: String {
        switch kind {
        case .receive(let supplier?): "Recepción de \(supplier)"
        case .receive(nil): "Recepción"
        case .count: "Conteo en \(store)"
        }
    }
    public var summarySubtitle: String {
        switch kind {
        case .receive: "Entró a \(store) · hoy"
        case .count: "En \(store) · hoy"
        }
    }
    /// The summary's close button: it ends the sitting, saved lines stay saved.
    public var finishLabel: String {
        switch kind {
        case .receive: "Terminar recepción"
        case .count: "Terminar conteo"
        }
    }
    /// With lines saved the close button opens the summary; without, it just leaves.
    public var closeLabel: String { isEmpty ? "Cancelar" : "Terminar" }

    private static func units(_ n: Int) -> String { n == 1 ? "1 ud" : "\(n) uds" }
}

/// What the receive form hands back after a save: the line for the scanner's session. `receivingId` and `receivedAt`
/// are nil when the write was queued offline (it syncs later, and there is nothing to undo yet).
public struct ReceivedLine: Equatable, Sendable {
    public let quantity: Int
    /// Stock on hand when the form opened.
    public let before: Int?
    public let unitCost: Double
    /// A selling price changed in the same save.
    public let newPrice: Double?
    public let receivingId: String?
    public let receivedAt: Date?

    public init(quantity: Int, before: Int?, unitCost: Double, newPrice: Double?, receivingId: String?, receivedAt: Date?) {
        self.quantity = quantity
        self.before = before
        self.unitCost = unitCost
        self.newPrice = newPrice
        self.receivingId = receivingId
        self.receivedAt = receivedAt
    }
}
