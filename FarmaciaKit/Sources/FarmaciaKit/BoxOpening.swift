import Foundation

// MARK: - Abrir caja (board `AbrirCaja`)
//
// Opening N boxes moves them to their suelto at the same cost (POST /inventory/break-bulk).

public struct BreakBulkRequest: Codable, Equatable, Sendable {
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
    /// Someone must check whether it opened before it can be sent again.
    public private(set) var needsAnswer = false
    /// When the opening without an answer was sent.
    public private(set) var sentAt: Date?
    public let maximum: Int
    private let boxId: String, pieces: Int, looseNow: Int
    /// Oldest received first: the order boxes are taken in.
    private let lots: [BatchValuation]
    private let now: Date
    private let requestId: String

    public init(boxId: String, pieces: Int, looseNow: Int, lots: [BatchValuation], now: Date = Date(), pending: PendingBoxOpening? = nil) {
        self.boxId = boxId
        self.pieces = pieces
        self.looseNow = looseNow
        self.lots = BatchValuation.fifoOrder(lots).filter { $0.quantity > 0 }
        self.now = now
        maximum = self.lots.reduce(0) { $0 + $1.quantity }
        requestId = pending?.request.clientRequestId ?? UUID().uuidString
        if let pending {
            count = pending.request.boxQuantity
            markMayHaveOpened(sentAt: pending.sentAt)
        }
    }

    public mutating func setCount(_ value: Int) {
        guard !mayHaveOpened else { return }
        count = max(1, min(value, maximum))
    }

    public mutating func markMayHaveOpened(sentAt date: Date) { (mayHaveOpened, needsAnswer, sentAt) = (true, true, date) }

    /// Nil unless someone must check.
    public var questionText: String? {
        guard needsAnswer, let sentAt else { return nil }
        let sent = count == 1 ? "se mandó abrir 1 caja y no hubo respuesta: puede que ya se haya abierto"
            : "se mandaron abrir \(Self.boxes(count)) y no hubo respuesta: puede que ya se hayan abierto"
        return "El \(DisplayDate.timestamp(sentAt)) \(sent). Revisa Movimientos antes de seguir."
    }

    /// In the list: those to check, those that can be opened, those with no box here.
    public static func order(boxes: Int, isPending: Bool) -> Int { isPending ? 0 : boxes > 0 ? 1 : 2 }

    /// Checked in Movimientos: it can be sent again, still as the same opening, so a server that saved it can tell.
    public mutating func confirmNotOpened() {
        needsAnswer = false
        count = min(count, max(1, maximum))
    }

    public var request: BreakBulkRequest { BreakBulkRequest(boxProductId: boxId, boxQuantity: count, clientRequestId: requestId) }

    /// The first box out is expired: its pieces would be too, so it's written off first.
    public var isBlocked: Bool { lots.first.map(isExpired) ?? false }
    public var expiredBoxes: Int { lots.filter(isExpired).reduce(0) { $0 + $1.quantity } }
    public var canOpen: Bool { maximum > 0 && pieces > 0 && !isBlocked && !needsAnswer }

    public var boxChange: String { "\(maximum) → \(maximum - count)" }
    public var looseChange: String { "\(looseNow) → \(looseNow + count * pieces)" }
    public var addedPieces: String { Self.plural(count * pieces, "pieza", "piezas") }
    public var title: String { "Abrir \(Self.boxes(count)) · +\(addedPieces)" }

    /// Why it can't be opened now; nil when the first box isn't expired.
    public var blockedText: String? {
        guard isBlocked, let expiry = lots.first?.expiryDate else { return nil }
        return "La caja que sale primero venció el \(Expiry.display(expiry)): sus piezas saldrían vencidas. Regístrala como merma y después abre la siguiente."
    }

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

    /// A repeat refused because the server has this opening with another count: the first try did open. Nil for any other error.
    public static func alreadyOpenedText(_ error: Error) -> String? {
        guard case .refused(let refusal) = error as? NetworkError, refusal.code == "CLIENT_REQUEST_ID_REUSED" else { return nil }
        return "El primer intento sí abrió la caja. Este no abrió otra."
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

    static func plural(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }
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

/// The opening sent from this device that has no answer yet, by store and box: it outlives the screen and the app.
public struct PendingBoxOpening: Codable, Equatable, Sendable {
    public let request: BreakBulkRequest
    public let sentAt: Date

    public init(request: BreakBulkRequest, sentAt: Date) {
        self.request = request
        self.sentAt = sentAt
    }

    private static func key(_ locationId: String, _ boxId: String) -> String { "boxOpening.\(locationId).\(boxId)" }

    public func save(to defaults: UserDefaults, locationId: String) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key(locationId, request.boxProductId))
    }

    public static func load(_ defaults: UserDefaults, locationId: String, boxId: String) -> PendingBoxOpening? {
        defaults.data(forKey: key(locationId, boxId)).flatMap { try? JSONDecoder().decode(PendingBoxOpening.self, from: $0) }
    }

    /// Which of these boxes have one.
    public static func boxes(_ defaults: UserDefaults, locationId: String, among boxIds: [String]) -> Set<String> {
        Set(boxIds.filter { load(defaults, locationId: locationId, boxId: $0) != nil })
    }

    public static func clear(_ defaults: UserDefaults, locationId: String, boxId: String) {
        defaults.removeObject(forKey: key(locationId, boxId))
    }
}

/// The card over the list after opening, with the server's figures: a repeat answers with the first
/// opening, whose pieces the list may already count. `looseTotal`: the pieces there are now.
public struct BoxOpened: Equatable, Sendable {
    public let title: String
    public let detail: String?

    public init(boxes: Int, pieces: Int, box: String, loose: String, looseTotal: Int?, store: String) {
        title = "Abriste \(BoxOpening.boxes(boxes)) de \(box)"
        detail = "+\(BoxOpening.plural(pieces, "pieza", "piezas")) de \(loose) en \(store)."
            + (looseTotal.map { " Ahora hay \(BoxOpening.plural($0, "suelta", "sueltas"))." } ?? "")
    }

    /// Only a line, without figures.
    public init(title: String) {
        self.title = title
        detail = nil
    }
}
