import Foundation

// MARK: - Transfer requests and text
//
// POST /transfers/batch sends many products in one shipment (all or nothing).
// POST /transfers/shipments/:id/receive takes in a shipment sent with "Confirmar al llegar".

public struct TransferBatchRequest: Encodable, Equatable, Sendable {
    public struct Item: Encodable, Equatable, Sendable {
        public let productId: String
        public let quantity: Int
    }

    public let toLocationId: String
    public let clientRequestId: String
    public let receiveOnSend: Bool
    public let items: [Item]
}

public enum TransferStatus: String, Sendable {
    case pending = "PENDING"
    case inTransit = "IN_TRANSIT"
    case received = "RECEIVED"
    case cancelled = "CANCELLED"

    public var title: String {
        switch self {
        case .pending: "Pendiente"
        case .inTransit: "En tránsito"
        case .received: "Recibida"
        case .cancelled: "Cancelada"
        }
    }

    /// The title for a status as sent; one this app doesn't know shows as is, so a new
    /// server value doesn't fail a whole list (models decode `status` as a String).
    public static func title(raw: String) -> String {
        TransferStatus(rawValue: raw)?.title ?? raw
    }
}

/// A batch stops at its first failing item and returns one `{ code, message, productId }`.
public enum TransferError {
    public static func message(code: String?, productName: String?, available: Int?,
                               destination: String, fallback: String) -> String {
        let name = productName ?? "Un producto"
        switch code {
        case "INSUFFICIENT_STOCK":
            guard let available else { return "\(name): no hay suficientes en esta tienda" }
            return "\(name): solo hay \(available) en esta tienda"
        case "PRODUCT_NOT_SOLD_AT_LOCATION": return "\(name) no se vende en \(destination)"
        case "LOCATION_NOT_CUT_OVER": return "Esta tienda aún no ha hecho su corte"
        case "DESTINATION_NOT_CUT_OVER": return "\(destination) aún no ha hecho su corte"
        case "CLIENT_REQUEST_ID_REUSED": return "No se pudo enviar. Toca Enviar de nuevo."
        case "RECEIVE_ON_SEND_NOT_ALLOWED": return "No tienes acceso a \(destination): envía con «Confirmar al llegar»"
        default: return fallback
        }
    }
}

extension TransferError {
    /// The id was used by another store's send: a client bug, so the list gets a new id.
    public static func needsNewRequestId(code: String) -> Bool {
        code == "CLIENT_REQUEST_ID_REUSED"
    }

    public static let mayHaveSentText =
        "Puede que ya se haya enviado. Revisa Recientes antes de cambiar la lista; reenviarla tal cual no la duplica."

    /// The send worked; only Square's copy of the stock is behind (owner-only retry, on the web).
    public static func squareFailed(product: String) -> String {
        "\(product): Square no se actualizó. El dueño puede reintentarlo en la web."
    }
}

/// The "Por recibir" form: one received quantity per product. The API takes one per
/// lot (FIFO line), so a shortfall comes off the last lot first, then the one before.
public struct ShipmentReceipt: Equatable, Sendable {
    public struct LotLine: Equatable, Sendable {
        public let id: String
        public let quantity: Int
        public init(id: String, quantity: Int) { self.id = id; self.quantity = quantity }
    }

    public struct Transfer: Equatable, Sendable {
        public let id: String
        public let lines: [LotLine]
        public init(id: String, lines: [LotLine]) { self.id = id; self.lines = lines }
    }

    public struct Line: Encodable, Equatable, Sendable {
        public let transferLineId: String
        public let quantityReceived: Int
    }

    public struct Request: Encodable, Equatable, Sendable {
        /// Omitted when nothing was edited: every line arrives as sent.
        public let lines: [Line]?
    }

    public let transfers: [Transfer]
    /// Received per transfer (product); a missing entry arrives as sent.
    public var received: [String: Int] = [:]

    public init(transfers: [Transfer]) { self.transfers = transfers }

    public func sent(for transferId: String) -> Int {
        transfers.first { $0.id == transferId }?.lines.reduce(0) { $0 + $1.quantity } ?? 0
    }

    public var request: Request {
        var overrides: [Line] = []
        for transfer in transfers {
            guard let got = received[transfer.id] else { continue }
            var short = sent(for: transfer.id) - got
            guard short > 0 else { continue }
            for lot in transfer.lines.reversed() where short > 0 {
                let taken = min(short, lot.quantity)
                short -= taken
                overrides.append(Line(transferLineId: lot.id, quantityReceived: lot.quantity - taken))
            }
        }
        overrides.sort { $0.transferLineId < $1.transferLineId }
        return Request(lines: overrides.isEmpty ? nil : overrides)
    }

    public func note(for transferId: String) -> String? {
        guard let got = received[transferId] else { return nil }
        let sentQty = sent(for: transferId)
        if got < 0 { return "La cantidad no puede ser negativa" }
        if got > sentQty { return "No puede ser más de \(sentQty)" }
        let short = sentQty - got
        if short == 0 { return nil }
        if got == 0 { return sentQty == 1 ? "No llegó: se registra como perdida en el camino." : "No llegó ninguna: las \(sentQty) se registran como perdidas en el camino." }
        return short == 1 ? "Falta 1: se registra como perdida en el camino." : "Faltan \(short): se registran como perdidas en el camino."
    }

    public var canReceive: Bool {
        received.allSatisfy { id, got in got >= 0 && got <= sent(for: id) }
    }
}

/// Transferencias' lists from GET /transfers/shipments (shipments either side of this store).
public enum ShipmentList {
    public static let recentLimit = 10

    /// Por recibir: in transit to this store. Everything else goes in Recientes.
    public static func isToReceive(inTransit: Bool, toLocationId: String, current: String?) -> Bool {
        inTransit && toLocationId == current
    }

    public static func recent<T>(_ shipments: [T]) -> [T] {
        Array(shipments.prefix(recentLimit))
    }
}

// MARK: - En camino (board `EnCamino`)

public extension ShipmentReceipt {
    var missing: Int { sentTotal - gotTotal }

    var barText: String { 
        if missing == 0 { return "Llegó todo lo enviado" }
        let products = transfers.count { got($0) < sent(for: $0.id) }
        return "\(missing == 1 ? "Falta" : "Faltan") \(Self.units(missing)) en \(products) \(products == 1 ? "producto" : "productos")"
     }

    var barFigure: String { "\(gotTotal) de \(sentTotal)" }

    var confirmTitle: String { missing == 1 ? "¿Falta 1 unidad?" : "¿Faltan \(missing) unidades?" }

    func receiveTitle(store: String) -> String { gotTotal == 0 ? "Registrar que no llegó nada" : "Recibir \(Self.units(gotTotal)) en \(store)" }

    func doneText(store: String) -> String { 
        let arrived = "\(Self.units(gotTotal)) \(gotTotal == 1 ? "ya está" : "ya están") en el inventario de \(store)."
        let lost = "\(Self.units(missing)) \(missing == 1 ? "quedó como perdida" : "quedaron como perdidas") en el camino."
        return [gotTotal > 0 ? arrived : nil, missing > 0 ? lost : nil].compactMap { $0 }.joined(separator: " ")
     }

    private func got(_ transfer: Transfer) -> Int { received[transfer.id] ?? sent(for: transfer.id) }
    private var sentTotal: Int { transfers.reduce(0) { $0 + sent(for: $1.id) } }
    private var gotTotal: Int { transfers.reduce(0) { $0 + got($1) } }
    private static func units(_ count: Int) -> String { "\(count) \(count == 1 ? "ud" : "uds")" }
}

/// One lot of a shipment, as it left the other store.
public struct ShippedLot: Sendable {
    let quantity: Int, expiry: Date?, lotNumber: String?

    public init(quantity: Int, expiry: Date?, lotNumber: String?) {
        self.quantity = quantity
        self.expiry = expiry
        self.lotNumber = lotNumber
    }

    /// A line per lot; the quantity only when there are several.
    public static func text(_ lots: [ShippedLot], now: Date = Date()) -> String {
        lots.map { lot in
            [lots.count > 1 ? "\(lot.quantity)" : nil,
             lot.expiry.map { Expiry.lotStatus($0, now: now) } ?? "sin caducidad registrada",
             lot.lotNumber.map { "lote \($0)" }].compactMap { $0 }.joined(separator: " · ")
        }.joined(separator: "\n")
    }

    /// The first one that can still be sold, when it's close enough to put it at the front of the shelf (the board's 60 days).
    static func whenIfSoon(_ lots: [ShippedLot], now: Date) -> String? {
        let days = { Expiry.daysUntil($0, now: now) }
        return lots.compactMap(\.expiry).filter { days($0) > 0 && days($0) <= 60 }.min().map { Expiry.when($0, now: now) }
    }

    static func expiredUnits(_ lots: [ShippedLot], now: Date) -> Int {
        lots.filter { $0.expiry.map { Expiry.isExpired($0, now: now) } ?? false }.reduce(0) { $0 + $1.quantity }
    }

    /// The tone of the worst lot.
    public static func tone(_ lots: [ShippedLot], now: Date = Date()) -> Tone {
        if expiredUnits(lots, now: now) > 0 { return .critical }
        return whenIfSoon(lots, now: now) == nil ? .neutral : .caution
    }
}

/// The receiving screen's warnings. A lot can expire on the way: it's counted in like the rest, then written off.
public enum ShipmentExpiry {
    public struct Warning: Equatable, Sendable {
        public let text: String
        public let tone: Tone
    }

    public static func warnings(_ products: [(name: String, lots: [ShippedLot])], now: Date = Date()) -> [Warning] {
        let expired = products.compactMap { product -> String? in
            let units = ShippedLot.expiredUnits(product.lots, now: now)
            return units == 0 ? nil : "\(product.name) (\(units) \(units == 1 ? "ud" : "uds"))"
        }
        let soon = products.compactMap { product in ShippedLot.whenIfSoon(product.lots, now: now).map { "\(product.name) (\($0))" } }
        var warnings: [Warning] = []
        if !expired.isEmpty {
            let list = expired.joined(separator: " · ")
            warnings.append(.init(text: expired.count == 1
                ? "1 llega vencido: \(list). Recíbelo, no lo pongas a la venta y regístralo como merma."
                : "\(expired.count) llegan vencidos: \(list). Recíbelos, no los pongas a la venta y regístralos como merma.", tone: .critical))
        }
        if !soon.isEmpty {
            let list = soon.joined(separator: " · ")
            warnings.append(.init(text: soon.count == 1
                ? "1 llega por vencer: \(list). Acomódalo al frente para que se venda primero."
                : "\(soon.count) llegan por vencer: \(list). Acomódalos al frente para que se vendan primero.", tone: .caution))
        }
        return warnings
    }
}
