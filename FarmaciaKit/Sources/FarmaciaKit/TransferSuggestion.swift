import Foundation

// MARK: - Para traspasar (board `ParaTraspasar`)

/// GET /transfers/suggestions: what this store can send another one. The server works out how much; this says why.
public struct TransferSuggestion: Decodable, Equatable, Identifiable, Sendable {
    public struct Item: Decodable, Equatable, Sendable { public let id: String, name: String }
    struct Blocked: Decodable, Equatable, Sendable { let expiredUnits: Int }

    public struct Note: Equatable, Sendable {
        public let text: String
        public let tone: Tone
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

    public func note(quantity: Int, store: String) -> Note? {
        if isBlocked {
            let units = expiredUnits == 1 ? "1 ud vencida aquí y saldría primero. Regístrala" : "\(expiredUnits) uds vencidas aquí y saldrían primero. Regístralas"
            return Note(text: "Hay \(units) como merma y la sugerencia vuelve sola.", tone: .critical)
        }
        var lines: [String] = []
        if let days = firstLotDaysToExpiry {
            // The lot's size isn't sent: over the suggestion, every unit counts as if it left from it.
            let sellsBefore = Int(destRatePerWeek / 7 * Double(days)), atRisk = quantity - max(sellsBefore, suggested)
            if atRisk > 0 {
                return Note(text: "Con \(quantity), \(atRisk) \(atRisk == 1 ? "podría" : "podrían") vencer en \(store) antes de venderse (vencen en \(days) d).", tone: .critical)
            }
            if let originalSuggested, quantity == suggested {
                lines.append("Enviamos \(suggested) en lugar de \(originalSuggested): las que salen primero vencen en \(days) d y \(store) vende \(rateText).")
            } else {
                lines.append("Salen del lote que vence en \(days) d. \(store) vende \(rateText): alcanza a venderlas a tiempo.")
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
