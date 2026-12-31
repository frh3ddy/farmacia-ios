import Foundation

// MARK: - Transfer draft (Más → Transferencias)
//
// The products being sent to another store in one POST /transfers/batch. The batch
// refuses a repeated productId, so a re-pick edits its line (and moves it to the top).

public struct TransferDraft: Equatable, Sendable, Codable {
    public struct Line: Equatable, Identifiable, Sendable, Codable {
        public let productId: String
        public let name: String
        /// On hand at this (the sending) store, when the line was added or last refreshed.
        public internal(set) var available: Int
        public var quantity: Int
        public let imageUrl: String?
        public var id: String { productId }

        /// Under its name. More than there is shows `lineIssue` instead of a negative.
        public var facts: String {
            if available <= 0 { return "Sin existencias aquí" }
            return quantity > available ? "Hay \(available) aquí" : "Hay \(available) aquí · quedan \(available - quantity)"
        }

        public init(productId: String, name: String, available: Int, quantity: Int, imageUrl: String? = nil) {
            self.productId = productId
            self.name = name
            self.available = available
            self.quantity = quantity
            self.imageUrl = imageUrl
        }
    }

    public private(set) var lines: [Line] = []
    /// Same for every retry of this draft, so a resend after a timeout can't ship twice.
    public private(set) var clientRequestId: String
    /// Enviar timed out (it may have gone through), and the list changed since: a
    /// resend goes as a new shipment, so it can arrive twice. Saved with the list.
    private var mayHaveSent = false
    private var editedSinceMayHaveSent = false

    public init(clientRequestId: String = UUID().uuidString) {
        self.clientRequestId = clientRequestId
    }

    private enum CodingKeys: String, CodingKey {
        case lines, clientRequestId, mayHaveSent, editedSinceMayHaveSent
    }

    /// The saved list (TransferDraftStore): fields added after the lines and the id
    /// default when missing, so a new field doesn't lose a list saved before it.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lines = try container.decode([Line].self, forKey: .lines)
        clientRequestId = try container.decode(String.self, forKey: .clientRequestId)
        mayHaveSent = try container.decodeIfPresent(Bool.self, forKey: .mayHaveSent) ?? false
        editedSinceMayHaveSent = try container.decodeIfPresent(Bool.self, forKey: .editedSinceMayHaveSent) ?? false
    }

    /// The sheet's save: the line takes this quantity (a re-pick edits it, it doesn't add)
    /// and goes first, so the newest pick is on top. Unknown stock (`nil`) counts as none.
    public mutating func set(productId: String, name: String, available: Int?, quantity: Int, imageUrl: String? = nil) {
        edited()
        lines.removeAll { $0.productId == productId }
        lines.insert(Line(productId: productId, name: name, available: available ?? 0, quantity: quantity, imageUrl: imageUrl), at: 0)
    }

    // MARK: The product sheet

    /// Where the sheet's stepper starts: the listed quantity for a re-pick, else 1 (0 with no stock).
    public func sheetStart(productId: String, available: Int?) -> Int {
        if let line = lines.first(where: { $0.productId == productId }) { return line.quantity }
        return (available ?? 0) > 0 ? 1 : 0
    }

    public func sheetAction(productId: String) -> String {
        lines.contains { $0.productId == productId } ? "Guardar" : "Agregar"
    }

    /// The sheet's + and each row's −/+: 1 up to this store's stock (0...0 with none).
    /// Typing more still shows `lineIssue`; it isn't clamped silently.
    public static func stepRange(available: Int?) -> ClosedRange<Int> {
        guard let available, available > 0 else { return 0...0 }
        return 1...available
    }

    public mutating func remove(productId: String) {
        edited()
        lines.removeAll { $0.productId == productId }
    }

    public mutating func setQuantity(_ quantity: Int, for productId: String) {
        guard let index = lines.firstIndex(where: { $0.productId == productId }) else { return }
        edited()
        lines[index].quantity = quantity
    }

    /// The row's −/+: − at 1 takes the product off the list.
    public mutating func step(to quantity: Int, for productId: String) {
        if quantity < 1 { remove(productId: productId) } else { setQuantity(quantity, for: productId) }
    }

    /// The same shipment without those products: they stay in the list.
    public func without(_ productIds: Set<String>) -> TransferDraft {
        var copy = self
        copy.lines.removeAll { productIds.contains($0.productId) }
        return copy
    }

    /// `without`: the products that can't go now.
    public func sendTitle(store: String?, without: Set<String> = []) -> String {
        let lines = self.without(without).lines
        if lines.isEmpty, !self.lines.isEmpty { return "Nada que enviar" }
        let units = lines.reduce(0) { $0 + $1.quantity }
        guard units > 0 else { return "Enviar" }
        return "Enviar \(units) \(units == 1 ? "ud" : "uds")" + (store.map { " a \($0)" } ?? "")
    }

    // MARK: Enviar timed out

    /// No answer to Enviar: the list and its request id stay, so resending as is can't ship twice.
    public mutating func markMayHaveSent() {
        mayHaveSent = true
    }

    /// Shown while the list changed after a send that may have gone through.
    public var sendWarning: String? {
        mayHaveSent && editedSinceMayHaveSent
            ? "Puede que el envío anterior sí haya llegado. Si llegó, los cambios de cantidad no se enviarán. Revisa Recientes."
            : nil
    }

    private mutating func edited() {
        if mayHaveSent { editedSinceMayHaveSent = true }
    }

    /// This store's stock now, by product id (a saved list's numbers go stale). A
    /// product missing from `stock` (deleted, or the refresh failed) keeps its number.
    @discardableResult
    public mutating func refreshAvailable(_ stock: [String: Int]) -> [TransferStockChange] {
        var changes: [TransferStockChange] = []
        for index in lines.indices {
            guard let now = stock[lines[index].productId], now != lines[index].available else { continue }
            changes.append(.init(name: lines[index].name, before: lines[index].available, after: now))
            lines[index].available = now
        }
        return changes
    }

    // MARK: Checks (every line is checked before sending: the batch reports only its first failure)

    public static let maxItems = 100

    public static func lineIssue(quantity: Int, available: Int) -> String? {
        if available <= 0 { return "Sin existencias en esta tienda" }
        if quantity <= 0 { return "La cantidad debe ser mayor que cero" }
        if quantity > available { return "Solo hay \(available) en esta tienda" }
        return nil
    }

    public var capIssue: String? {
        lines.count > Self.maxItems ? "Máximo \(Self.maxItems) productos por envío" : nil
    }

    /// What to fix before Enviar can send, or nil when it can. `refreshingStock`: the
    /// saved list's stock is reloading; checking against the old numbers could be wrong.
    public func sendIssue(destinationId: String?, refreshingStock: Bool = false) -> String? {
        if refreshingStock { return "Actualizando existencias…" }
        if destinationId == nil { return "Elige la sucursal destino" }
        if lines.isEmpty { return "Agrega al menos un producto" }
        if let capIssue { return capIssue }
        if lines.contains(where: { Self.lineIssue(quantity: $0.quantity, available: $0.available) != nil }) {
            return "Revisa las cantidades marcadas"
        }
        return nil
    }

    public func canSend(destinationId: String?) -> Bool {
        sendIssue(destinationId: destinationId) == nil
    }

    // MARK: Destination

    /// Every open store but this one (`inactive`: stores GET /locations marks closed).
    public static func destinations(all: [String], inactive: Set<String> = [], current: String?) -> [String] {
        all.filter { $0 != current && !inactive.contains($0) }
    }

    /// Today's two-store case needs no picking.
    public static func defaultDestination(all: [String], inactive: Set<String> = [], current: String?) -> String? {
        let others = destinations(all: all, inactive: inactive, current: current)
        return others.count == 1 ? others[0] : nil
    }

    // MARK: Text

    public var summary: String {
        Self.summary(products: lines.count, pieces: lines.reduce(0) { $0 + $1.quantity })
    }

    /// "3 productos · 24 unidades" (a box product's unit is the box): a draft's, or a shipment's as the server returned it.
    public static func summary(products: Int, pieces: Int) -> String {
        (products == 1 ? "1 producto" : "\(products) productos") + " · " + (pieces == 1 ? "1 unidad" : "\(pieces) unidades")
    }

    /// The scanner's confirmation of the product just added; nil: it isn't in the list.
    public func listedText(productId: String) -> String? {
        lines.first { $0.productId == productId }.map { "\($0.name) · \($0.quantity == 1 ? "1 unidad" : "\($0.quantity) unidades")" }
    }

    /// The line under each product in the picker.
    public static func pickerSubtitle(sku: String?, available: Int?) -> String {
        let stock = (available ?? 0) > 0 ? "hay \(available ?? 0) aquí" : "sin existencias aquí"
        guard let sku, !sku.isEmpty else { return stock.prefix(1).uppercased() + stock.dropFirst() }
        return "SKU \(sku) · \(stock)"
    }

    /// At the end of a search result; nil: there's none here, so it can't be sent.
    public func searchAction(productId: String, available: Int?) -> String? {
        guard (available ?? 0) > 0 else { return nil }
        return lines.first { $0.productId == productId }.map { "En la lista · \($0.quantity)" } ?? "+ Agregar"
    }

    /// Under the results: `stock` is each one's here.
    public static func searchNote(stock: [Int?]) -> String {
        let none = stock.count { ($0 ?? 0) <= 0 }
        return [
            none == 0 ? nil : "\(none) sin existencias aquí: no se \(none == 1 ? "puede" : "pueden") enviar.",
            none == stock.count ? nil : "Toca uno para elegir cuántas.",
        ].compactMap { $0 }.joined(separator: " ")
    }

    /// The action bar's line while the list is on its way to the server.
    public static func sendingText(destination: String, products: Int, pieces: Int) -> String {
        "Enviando \(summary(products: products, pieces: pieces)) a \(destination)…"
    }

    /// A shipment's row in Recientes, seen from this store.
    public static func direction(from origin: String, to destination: String, outgoing: Bool) -> String {
        outgoing ? "Para \(destination)" : "De \(origin)"
    }

    // MARK: Sending

    public func request(destinationId: String, receiveOnSend: Bool) -> TransferBatchRequest {
        TransferBatchRequest(
            toLocationId: destinationId,
            clientRequestId: clientRequestId,
            receiveOnSend: receiveOnSend,
            items: lines.map { .init(productId: $0.productId, quantity: $0.quantity) }
        )
    }

    /// CLIENT_REQUEST_ID_REUSED (or a store switch): the same list, as a new shipment.
    public mutating func renewRequestId(_ clientRequestId: String = UUID().uuidString) {
        self.clientRequestId = clientRequestId
    }

    /// After a successful send: a new list is a new shipment.
    public mutating func reset(clientRequestId: String = UUID().uuidString) {
        self = TransferDraft(clientRequestId: clientRequestId)
    }

    /// After a successful send, with the products in the server's shipment (a replayed request
    /// returns the first one): the rest stay, as a new shipment.
    public mutating func markSent(_ productIds: Set<String>) {
        let kept = lines.filter { !productIds.contains($0.productId) }
        reset()
        lines = kept
    }

    /// The API lets the OWNER, or a manager at both stores, receive on send; anyone else
    /// sends "Confirmar al llegar", so the other store counts it.
    /// Whether this send lands at once: only when "Confirmar al llegar" is off and allowed off.
    public static func receivesOnSend(confirmOnArrival: Bool, allowed: Bool) -> Bool {
        !confirmOnArrival && allowed
    }

    public static func receiveOnSendAllowed(isOwner: Bool, accessibleStoreIds: Set<String>, destinationId: String) -> Bool {
        isOwner || accessibleStoreIds.contains(destinationId)
    }
}

/// The card over the list after a send, from the shipment the server returned (not the
/// draft: a replayed request returns the first shipment, as it is now).
public struct TransferSent: Equatable, Sendable {
    public let title: String, detail: String

    public init(destination: String, inTransit: Bool, products: Int, pieces: Int, left: Int, leftExpired: Int) {
        title = "\(inTransit ? "En camino" : "Enviado") a \(destination)"
        detail = "\(TransferDraft.summary(products: products, pieces: pieces)). "
            + (inTransit ? "\(destination) lo confirmará al recibir." : "Ya están en su inventario.")
            + (left == 0 ? "" : left == leftExpired ? " Lo que tenía vencidas sigue en la lista." : " Lo que no se envió sigue en la lista.")
    }
}
