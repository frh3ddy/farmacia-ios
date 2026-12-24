import Foundation

// MARK: - Loose Link (Sueltos)
//
// PATCH /products/:id/loose-link: links a box product to its suelto at the
// session's store. `quantity` (piezas por caja) lives on the box, same at every store.

public struct LooseLinkRequest: Encodable, Equatable, Sendable {
    public let looseProductId: String?
    public let quantity: Int?

    public init(looseProductId: String?, quantity: Int?) {
        self.looseProductId = looseProductId
        self.quantity = quantity
    }

    public static let unlink = LooseLinkRequest(looseProductId: nil, quantity: nil)

    private enum CodingKeys: String, CodingKey { case looseProductId, quantity }

    /// Always sends `looseProductId`: the API unlinks only on an explicit null; a
    /// missing key (what synthesized Encodable writes for nil) leaves the link as is.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(looseProductId, forKey: .looseProductId)
        try container.encodeIfPresent(quantity, forKey: .quantity)
    }
}

/// The "Vincular caja con suelto" form's rules, worded like the web (BreakBulkScreen.tsx).
public enum LooseLinkForm {
    public enum Check: Equatable, Sendable {
        case send(LooseLinkRequest)
        case fail(String)
    }

    /// The request to send, or why not. `quantity` is sent only when it changes the box's.
    public static func validate(boxId: String?, boxQuantity: Int?, sueltoId: String?, quantityText: String) -> Check {
        guard let boxId, let sueltoId else { return .fail("Elige el producto de caja y el producto suelto") }
        guard boxId != sueltoId else { return .fail("Un producto no puede ser su propio producto suelto") }
        let text = quantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            guard boxQuantity != nil else { return .fail("Este producto no tiene cantidad (piezas por caja) — indícala") }
            return .send(LooseLinkRequest(looseProductId: sueltoId, quantity: nil))
        }
        guard let quantity = Int(text), quantity > 0 else {
            return .fail("La cantidad debe ser un número entero mayor que cero")
        }
        return .send(LooseLinkRequest(looseProductId: sueltoId, quantity: quantity == boxQuantity ? nil : quantity))
    }

    public static func prefill(boxQuantity: Int?) -> String {
        boxQuantity.map(String.init) ?? ""
    }

    /// A search row's hint; `linked` means linked at this store (the API resolves it per store).
    public static func pickerSubtitle(sku: String?, quantity: Int?, linked: Bool) -> String {
        var parts = [sku.map { "SKU \($0)" } ?? "Sin SKU"]
        if let quantity { parts.append("cantidad \(quantity)") }
        if linked { parts.append("ya vinculado") }
        return parts.joined(separator: " · ")
    }

    public static func linkedText(box: String, suelto: String, store: String) -> String {
        "\"\(box)\" vinculado con \"\(suelto)\" en \(store)."
    }

    public static func unlinkedText(box: String, store: String) -> String {
        "\"\(box)\" desvinculado en \(store)."
    }

    // The linked boxes' list.

    /// "10 piezas por caja · hay 2 cajas y 4 sueltas".
    public static func rowText(quantity: Int?, boxes: Int, loose: Int) -> String {
        let pieces = quantity.map { $0 == 1 ? "1 pieza por caja" : "\($0) piezas por caja" } ?? "Faltan las piezas por caja"
        return "\(pieces) · hay \(BoxOpening.boxes(boxes)) y \(looseCount(loose))"
    }

    public static func looseCount(_ count: Int) -> String { count == 1 ? "1 suelta" : "\(count) sueltas" }

    /// Every word typed is in the box's or the suelto's name.
    public static func matches(_ query: String, names: [String]) -> Bool {
        func fold(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let name = fold(names.joined(separator: " "))
        return fold(query).split(separator: " ").allSatisfy { name.contains($0) }
    }

    public static func linkedEmptyText(store: String) -> String {
        "Ningún producto vinculado en \(store)."
    }
}

/// One box's link at a store, being made or changed.
public struct LooseLinkEdit: Equatable, Sendable {
    let boxId: String?
    let boxQuantity: Int?
    let sueltoId: String?
    /// The box's suelto today; nil for a new link.
    let originalSueltoId: String?
    let quantityText: String
    /// The store's links, box to suelto.
    let links: [String: String]

    public init(boxId: String?, boxQuantity: Int?, sueltoId: String?, originalSueltoId: String?, quantityText: String, links: [String: String]) {
        self.boxId = boxId
        self.boxQuantity = boxQuantity
        self.sueltoId = sueltoId
        self.originalSueltoId = originalSueltoId
        self.quantityText = quantityText
        self.links = links
    }

    private var pieces: Int? {
        Int(quantityText.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Nil while there's nothing to save, or it can't be.
    public var request: LooseLinkRequest? {
        guard pieces != nil, !isLoop,
              case .send(let request) = LooseLinkForm.validate(boxId: boxId, boxQuantity: boxQuantity, sueltoId: sueltoId, quantityText: quantityText),
              sueltoId != originalSueltoId || request.quantity != nil
        else { return nil }
        return request
    }

    /// The suelto opens, itself or through others, back into this box: the server refuses it.
    public var isLoop: Bool {
        guard let boxId else { return false }
        var next = sueltoId
        var seen = Set<String>()
        while let id = next, seen.insert(id).inserted {
            if id == boxId { return true }
            next = links[id]
        }
        return false
    }

    public var piecesNote: String? {
        guard let boxQuantity else {
            return pieces == nil ? "Esta caja no tiene piezas por caja. Escríbelas: sin ellas no se puede abrir, ni a mano ni por una venta." : nil
        }
        guard let pieces, pieces != boxQuantity else { return nil }
        return "Cambia de \(boxQuantity) a \(pieces) en todas las sucursales. Desde ahora, cada caja que se abra, a mano o por una venta, da \(Self.count(pieces))."
    }

    public func title(store: String) -> String {
        guard originalSueltoId != nil else { return "Vincular en \(store)" }
        guard let boxQuantity, let pieces, pieces != boxQuantity else { return "Guardar" }
        return "Guardar · \(Self.count(pieces)) en todas las sucursales"
    }

    private static func count(_ pieces: Int) -> String { pieces == 1 ? "1 pieza" : "\(pieces) piezas" }
}
