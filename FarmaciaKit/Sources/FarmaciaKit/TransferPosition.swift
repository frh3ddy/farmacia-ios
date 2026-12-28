import Foundation

/// What a listed product has here and at the destination (`POST /transfers/positions`), by product id.
public struct TransferPosition: Decodable, Equatable, Sendable {
    struct Destination: Decodable, Equatable, Sendable { let ratePerWeek: Double? }

    let sellable: Int, expired: Int
    /// 0 or less: expired. Nil: no date, or no stock.
    let firstLotDaysToExpiry: Int?
    let firstLotQuantity: Int
    let destination: Destination?

    /// The first lot out is expired: the server refuses the send.
    var isBlocked: Bool { expired > 0 && (firstLotDaysToExpiry ?? 1) <= 0 }

    var isUndated: Bool { firstLotQuantity > 0 && firstLotDaysToExpiry == nil }

    var isSoon: Bool { firstLotDaysToExpiry.map { $0 > 0 && $0 <= Expiry.warningDays } ?? false }

    func note(quantity: Int, store: String, now: Date) -> TransferSuggestion.Note? {
        if hasLaterExpired(quantity: quantity) {
            let units = expired == 1 ? "1 ud vencida en otro lote" : "\(expired) uds vencidas en otro lote"
            return .init(text: "Hay \(units). Más de \(firstLotQuantity) pueden no enviarse hasta que \(expired == 1 ? "la" : "las") registres como merma.", tone: .caution)
        }
        if isSoon, let days = firstLotDaysToExpiry {
            if let rate = destination?.ratePerWeek {
                let atRisk = min(quantity, firstLotQuantity) - Int(rate / 7 * Double(days))
                if atRisk > 0 { return .atRisk(atRisk, of: quantity, store: store, days: days, now: now) }
            }
            return .init(text: "Salen de un lote que \(Expiry.when(daysUntil: days, now: now)).", tone: .caution)
        }
        return nil
    }

    /// An expired lot after the first: only the first lot's size is known, so past it the send may be refused.
    func hasLaterExpired(quantity: Int) -> Bool { expired > 0 && !isBlocked && quantity > firstLotQuantity }
}

public struct TransferPositionsRequest: Encodable, Equatable, Sendable {
    public let toLocationId: String?
    public let productIds: [String]
}

public struct TransferPositionsResponse: Decodable, Sendable {
    public let data: [String: TransferPosition]
}

public extension TransferDraft {
    func positionsRequest(toLocationId: String?) -> TransferPositionsRequest? {
        lines.isEmpty ? nil : .init(toLocationId: toLocationId, productIds: lines.prefix(Self.maxItems).map(\.productId))
    }
}
