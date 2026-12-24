import Foundation

// MARK: - Abrir caja (board `AbrirCaja`)
//
// Opening N boxes moves them to their suelto at the same cost (POST /inventory/break-bulk).

public struct BreakBulkRequest: Encodable, Equatable, Sendable {
    public let boxProductId: String
    public let boxQuantity: Int
    /// The same for every try of one opening, so a repeat doesn't open another box.
    public let clientRequestId: String
}

/// How many boxes to open, and what that changes.
public struct BoxOpening: Equatable, Sendable {
    public struct Note: Equatable, Sendable {
        public let text: String
        public let tone: Tone
    }

    public private(set) var count = 1
    /// No answer came: it may be open already. The count stays, so a repeat is the same opening.
    public private(set) var mayHaveOpened = false
    public let maximum: Int
    private let boxId: String, pieces: Int, looseNow: Int
    /// Oldest received first: the order boxes are taken in.
    private let lots: [BatchValuation]
    private let now: Date
    private let requestId = UUID().uuidString

    public init(boxId: String, pieces: Int, looseNow: Int, lots: [BatchValuation], now: Date = Date()) {
        self.boxId = boxId
        self.pieces = pieces
        self.looseNow = looseNow
        self.lots = BatchValuation.fifoOrder(lots).filter { $0.quantity > 0 }
        self.now = now
        maximum = self.lots.reduce(0) { $0 + $1.quantity }
    }

    public mutating func setCount(_ value: Int) {
        guard !mayHaveOpened else { return }
        count = max(1, min(value, maximum))
    }

    public mutating func markMayHaveOpened() { mayHaveOpened = true }

    public var request: BreakBulkRequest { BreakBulkRequest(boxProductId: boxId, boxQuantity: count, clientRequestId: requestId) }

    /// The first box out is expired: its pieces would be too, so it's written off first.
    public var isBlocked: Bool { lots.first.map(isExpired) ?? false }
    public var expiredBoxes: Int { lots.filter(isExpired).reduce(0) { $0 + $1.quantity } }
    public var canOpen: Bool { maximum > 0 && pieces > 0 && !isBlocked }

    public var boxChange: String { "\(maximum) → \(maximum - count)" }
    public var looseChange: String { "\(looseNow) → \(looseNow + count * pieces)" }
    public var addedPieces: String { Self.plural(count * pieces, "pieza", "piezas") }
    public var title: String { "Abrir \(Self.boxes(count)) · +\(addedPieces)" }

    /// The pieces take the soonest date among the boxes opened.
    public var note: Note? {
        guard canOpen else { return nil }
        var left = count, dates: [Date] = []
        for lot in lots where left > 0 {
            left -= lot.quantity
            if let expiry = lot.expiryDate { dates.append(expiry) }
        }
        guard let soonest = dates.min() else {
            return Note(text: "\(count == 1 ? "Esta caja no tiene" : "Estas cajas no tienen") caducidad registrada: las piezas tampoco.", tone: .neutral)
        }
        let days = Expiry.daysUntil(soonest, now: now)
        return days <= 60
            ? Note(text: "Las piezas vencen en \(days) d (\(Expiry.display(soonest))): véndelas primero.", tone: .caution)
            : Note(text: "Las piezas vencen el \(Expiry.display(soonest)), como la caja más próxima a vencer de las que abres.", tone: .neutral)
    }

    public static func rowText(boxes count: Int, pieces: Int?) -> String {
        guard count > 0 else { return "Sin cajas aquí" }
        guard let pieces, pieces > 0 else { return "Hay \(boxes(count)) · faltan las piezas por caja" }
        return "Hay \(boxes(count)) · \(plural(pieces, "pieza", "piezas")) por caja"
    }

    public static func boxes(_ count: Int) -> String { plural(count, "caja", "cajas") }

    private func isExpired(_ lot: BatchValuation) -> Bool {
        lot.expiryDate.map { Expiry.daysUntil($0, now: now) <= 0 } ?? false
    }

    private static func plural(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }
}

/// GET /inventory/break-bulk/automatic: a box a sale opened, or a sale of pieces with no box to open.
public struct AutomaticOpening: Decodable, Equatable, Sendable {
    public let at: Date
    public let productName: String
    let kind: String
    let quantity: Int
    let why: String?

    /// Sold without registered pieces: the shelf needs a count or a box opened.
    public var isShort: Bool { kind == "covered" }

    public var figure: String { kind == "opened" ? "−\(BoxOpening.boxes(quantity))" : "−\(quantity)" }

    public var text: String {
        let what = isShort
            ? "\(quantity == 1 ? "Se vendió 1" : "Se vendieron \(quantity)") sin piezas registradas\(why.map { " (\($0))" } ?? "")"
            : "Abierta por una venta"
        return "\(what) · \(DisplayDate.timestamp(at))"
    }
}

public struct AutomaticOpeningsResponse: Decodable, Sendable { public let data: [AutomaticOpening] }
