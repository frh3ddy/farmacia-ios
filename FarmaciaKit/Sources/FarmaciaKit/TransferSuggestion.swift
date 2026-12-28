import Foundation

// MARK: - Para traspasar (board `ParaTraspasar`)

/// GET /transfers/suggestions: what this store can send another one. The server works out how much; this says why.
public struct TransferSuggestion: Decodable, Equatable, Identifiable, Sendable {
    public struct Item: Decodable, Equatable, Sendable { public let id: String, name: String }
    struct Blocked: Decodable, Equatable, Sendable { let expiredUnits: Int }

    public struct Note: Equatable, Sendable {
        public let text: String
        public let tone: Tone

        static func atRisk(_ units: Int, of quantity: Int, store: String, days: Int, now: Date) -> Note {
            Note(text: "Con \(quantity), \(units) \(units == 1 ? "podría" : "podrían") vencer en \(store) antes de venderse (\(Expiry.when(daysUntil: days, now: now, plural: true))).", tone: .critical)
        }
    }

    public let product: Item
    public let toLocationId: String
    public let suggested: Int
    let originalSuggested: Int?
    let destSellable: Int, destExpired: Int, destRatePerWeek: Double
    let originSellable: Int, originAfter: Int
    let firstLotDaysToExpiry: Int?
    let blocked: Blocked?

    public var id: String { "\(product.id)|\(toLocationId)" }
    /// The first lot out is expired and would ship first: the loss is recorded before it can be sent.
    public var isBlocked: Bool { blocked != nil }
    public var expiredUnits: Int { blocked?.expiredUnits ?? 0 }
    /// What's here for this store: units suggested to a store before it aren't.
    public var maxQuantity: Int { originAfter + suggested }

    public func facts(quantity: Int, store: String) -> String {
        [
            "\(store) tiene \(destSellable)\(destExpired > 0 ? " vendibles" : "")",
            "vende \(rateText)",
            isBlocked ? "aquí: \(originSellable) vendibles y \(expiredUnits) vencidas" : "aquí quedan \(maxQuantity - quantity)",
        ].joined(separator: " · ")
    }

    public func note(quantity: Int, store: String, now: Date = Date()) -> Note? {
        if isBlocked {
            let units = expiredUnits == 1 ? "1 ud vencida aquí y saldría primero. Regístrala" : "\(expiredUnits) uds vencidas aquí y saldrían primero. Regístralas"
            return Note(text: "Hay \(units) como merma y la sugerencia vuelve sola.", tone: .critical)
        }
        var lines: [String] = []
        if let days = firstLotDaysToExpiry {
            // The lot's size isn't sent: over the suggestion, every unit counts as if it left from it.
            let sellsBefore = Int(destRatePerWeek / 7 * Double(days)), atRisk = quantity - max(sellsBefore, suggested)
            if atRisk > 0 {
                return .atRisk(atRisk, of: quantity, store: store, days: days, now: now)
            }
            if let originalSuggested, quantity == suggested {
                lines.append("Enviamos \(suggested) en lugar de \(originalSuggested): las que salen primero \(Expiry.when(daysUntil: days, now: now, plural: true)) y \(store) vende \(rateText).")
            } else {
                lines.append("Salen del lote que \(Expiry.when(daysUntil: days, now: now)). \(store) vende \(rateText): alcanza a venderlas a tiempo.")
            }
        }
        if destExpired > 0 {
            let expired = destExpired == 1 ? "1 está vencida: contamos \(destSellable). Que la registre" : "\(destExpired) están vencidas: contamos \(destSellable). Que las registre"
            lines.append("\(store) tiene \(destSellable + destExpired), pero \(expired) como merma.")
        }
        return lines.isEmpty ? nil : Note(text: lines.joined(separator: " "), tone: .caution)
    }

    private var rateText: String { destRatePerWeek >= 1 ? "~\(Int(destRatePerWeek.rounded()))/sem" : "<1/sem" }
}

/// GET /transfers/suggestions: a product with stock here that isn't suggested, and why.
public struct TransferSkip: Decodable, Equatable, Sendable {
    let product: TransferSuggestion.Item
    let reason: String
}

public struct TransferSuggestionsResponse: Decodable, Sendable {
    public struct Lists: Decodable, Sendable { public let suggestions: [TransferSuggestion], skipped: [TransferSkip] }
    public let data: Lists
}

/// What's chosen on the screen: every suggestion that can be sent, until it's unchecked or edited.
public struct TransferPicks: Sendable {
    /// Replaced when the list loads again; what was edited stays.
    public var rows: [TransferSuggestion] = []
    public var skipped: [TransferSkip] = []
    /// The listed products' stock and dates, by product id: newer than the suggestions, so they win.
    public var positions: [String: TransferPosition] = [:]
    private var quantities: [String: Int] = [:]
    /// What the list already has of each product.
    private var listed: [String: Int] = [:]
    private var off: Set<String> = []

    public init(rows: [TransferSuggestion] = [], skipped: [TransferSkip] = []) {
        self.rows = rows
        self.skipped = skipped
    }

    public func quantity(_ row: TransferSuggestion) -> Int { min(quantities[row.id] ?? listed[row.product.id] ?? row.suggested, row.maxQuantity) }

    /// A product already in the list starts at the quantity it has there.
    public mutating func start(from draft: TransferDraft) {
        listed = Dictionary(draft.lines.map { ($0.productId, $0.quantity) }) { first, _ in first }
    }

    public func isOn(_ row: TransferSuggestion) -> Bool { !row.isBlocked && !off.contains(row.id) && quantity(row) > 0 }

    public mutating func toggle(_ row: TransferSuggestion) {
        if isOn(row) {
            off.insert(row.id)
        } else {
            off.remove(row.id)
            if quantity(row) == 0 { quantities[row.id] = nil }
        }
    }

    public mutating func setQuantity(_ quantity: Int, of row: TransferSuggestion) {
        quantities[row.id] = min(max(quantity, 0), row.maxQuantity)
    }

    public var picked: [TransferSuggestion] { rows.filter(isOn) }

    public var countText: String { "\(picked.count) de \(rows.count)" }

    public var totalText: String {
        let units = picked.reduce(0) { $0 + quantity($1) }
        return picked.isEmpty ? "Nada elegido" : "\(units) \(units == 1 ? "ud" : "uds") · \(picked.count) \(picked.count == 1 ? "producto" : "productos")"
    }

    public var buttonTitle: String { picked.isEmpty ? "Elige qué enviar" : "Agregar \(picked.count) al traspaso" }

    /// Over the list, before anything else.
    public func warning(store: String) -> String? {
        let blocked = rows.count(where: \.isBlocked), soon = rows.count { !$0.isBlocked && $0.firstLotDaysToExpiry != nil }
        let there = rows.count { !$0.isBlocked && $0.destExpired > 0 }
        let parts = [
            blocked == 0 ? nil : blocked == 1 ? "1 producto tiene vencidas que saldrían primero" : "\(blocked) productos tienen vencidas que saldrían primero",
            soon == 0 ? nil : soon == 1 ? "1 sale de un lote por vencer" : "\(soon) salen de lotes por vencer",
            there == 0 ? nil : "\(store) tiene vencidas en \(there) \(there == 1 ? "producto" : "productos")",
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ") + "."
    }

    /// One line per reason: it can be most of the catalog, so three names and how many more.
    public func skippedText(store: String) -> String? {
        let titles = [
            ("PAUSED_AT_DESTINATION", "Pausados en \(store)"), ("NO_STATS_AT_DESTINATION", "Sin historial de ventas en \(store) todavía"),
            ("SOLD_AT_ONE_STORE", "Solo se venden en una sucursal"), ("DISCONTINUED", "Descontinuados"), ("NOT_TRACKED", "Sin control de existencias"),
        ]
        let known = Set(titles.map(\.0))
        let groups = titles.map { reason, title in (title, skipped.filter { $0.reason == reason }) } + [("Por otra razón", skipped.filter { !known.contains($0.reason) })]
        let lines = groups.filter { !$0.1.isEmpty }.map { title, items in
            "\(title): \(items.prefix(3).map(\.product.name).joined(separator: ", "))\(items.count > 3 ? " y \(items.count - 3) más" : "")."
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    /// On top of the saved list, in this order. A product already there takes this quantity;
    /// with the same one its line isn't touched.
    public func add(to draft: inout TransferDraft) {
        for row in picked.reversed() {
            let line = draft.lines.first { $0.productId == row.product.id }
            guard line?.quantity != quantity(row) else { continue }
            draft.set(productId: row.product.id, name: row.product.name, available: row.maxQuantity, quantity: quantity(row),
                      imageUrl: line?.imageUrl)
        }
    }

    // MARK: In Traspasar

    /// Those that can be sent and aren't in the list yet.
    public func left(in draft: TransferDraft) -> [TransferSuggestion] {
        let listed = Set(draft.lines.map(\.productId))
        return rows.filter { !$0.isBlocked && !listed.contains($0.product.id) }
    }

    /// Under "Para traspasar a X": what's suggested, then only what the list still lacks.
    public func linkText(in draft: TransferDraft) -> String {
        let sendable = rows.filter { !$0.isBlocked }, left = left(in: draft)
        if sendable.isEmpty { return "Nada que sugerir por ahora" }
        if left.isEmpty { return "Ya están en la lista" }
        if left.count < sendable.count {
            return "\(left.count) \(left.count == 1 ? "sugerencia" : "sugerencias") más sin agregar · Revisar"
        }
        let units = left.reduce(0) { $0 + $1.suggested }
        return "\(left.count) \(left.count == 1 ? "producto sugerido" : "productos sugeridos") · \(units) \(units == 1 ? "ud" : "uds") · Revisar"
    }

    /// Listed products whose first lot out is expired: they aren't sent.
    public func blockedIds(in draft: TransferDraft) -> Set<String> { Set(draft.lines.map(\.productId).filter(isBlocked)) }

    /// Units to write off before it can be sent; 0 when it can.
    public func expiredUnits(productId: String) -> Int {
        isBlocked(productId) ? positions[productId]?.expired ?? row(productId)?.expiredUnits ?? 0 : 0
    }

    private func row(_ productId: String) -> TransferSuggestion? { rows.first { $0.product.id == productId } }

    private func isBlocked(_ productId: String) -> Bool { positions[productId]?.isBlocked ?? row(productId)?.isBlocked ?? false }

    private func isSoon(_ productId: String) -> Bool {
        !isBlocked(productId) && (positions[productId]?.isSoon ?? (row(productId)?.firstLotDaysToExpiry != nil))
    }

    /// Over the list: what to look at before sending.
    public func expiryWarning(in draft: TransferDraft) -> String? {
        let blocked = draft.lines.filter { isBlocked($0.productId) }, soon = draft.lines.count { isSoon($0.productId) }
        let parts = [
            blocked.isEmpty ? nil : blocked.count == 1 ? "\(blocked[0].name) tiene vencidas que saldrían primero: no se envía"
                : "\(blocked.count) productos tienen vencidas que saldrían primero: no se envían",
            soon == 0 ? nil : soon == 1 ? "1 sale de un lote por vencer" : "\(soon) salen de lotes por vencer",
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ") + "."
    }

    /// In the confirmation: what stays, what leaves from a lot that expires soon, and how it arrives.
    public func sendNotes(in draft: TransferDraft, from origin: String, to destination: String, receiveOnSend: Bool) -> [TransferSuggestion.Note] {
        let blocked = draft.lines.filter { isBlocked($0.productId) }, soon = draft.lines.filter { isSoon($0.productId) }
        let undated = draft.lines.count { positions[$0.productId]?.isUndated == true }
        func names(_ lines: [TransferDraft.Line]) -> String { lines.map(\.name).joined(separator: ", ") }
        return [
            blocked.isEmpty ? nil : .init(text: "\(names(blocked)) \(blocked.count == 1 ? "se queda" : "se quedan") en la lista hasta que registres la merma.", tone: .critical),
            soon.isEmpty ? nil : .init(text: "\(names(soon)): salen de un lote por vencer.", tone: .caution),
            // Said once: most of the stock has no date.
            undated == 0 ? nil : .init(text: undated == 1 ? "1 producto sin caducidad registrada: viaja sin fecha."
                : "\(undated) productos sin caducidad registrada: viajan sin fecha.", tone: .neutral),
            .init(text: receiveOnSend ? "Salen de \(origin) y entran a \(destination) en cuanto envíes."
                : "Quedan en camino hasta que \(destination) confirme lo que llegó.", tone: .neutral),
        ].compactMap { $0 }
    }

    /// The expiry note of a listed product.
    public func note(for line: TransferDraft.Line, store: String, now: Date = Date()) -> TransferSuggestion.Note? {
        let expired = expiredUnits(productId: line.productId), position = positions[line.productId]
        if isBlocked(line.productId) {
            let units = expired == 1 ? "1 ud vencida aquí y saldría primero. Regístrala" : "\(expired) uds vencidas aquí y saldrían primero. Regístralas"
            return .init(text: "Hay \(units) como merma para poder enviarlo.", tone: .critical)
        }
        // The suggestion says more (what was cut, the other store's expired), unless it's out of date.
        if let row = row(line.productId), !row.isBlocked, position?.hasLaterExpired(quantity: line.quantity) != true,
           let note = row.note(quantity: line.quantity, store: store, now: now) { return note }
        return position?.note(quantity: line.quantity, store: store, now: now)
    }
}
