import Foundation

// MARK: - Lot Expiry Request
//
// PATCH /inventory/lots/:batchId. The key is always sent: `null` clears the date.

public struct LotExpiryRequest: Encodable, Equatable, Sendable {
    public let expiryDate: String?

    /// `nil` when the month didn't change: the picker has no days, so saving
    /// would move a stored 15 Mar to 1 Mar.
    public static func make(picked: MonthYear?, current: Date?) -> LotExpiryRequest? {
        guard picked != current.map({ MonthYear(date: $0, timeZone: TimeZone(identifier: "UTC")!) }) else { return nil }
        return LotExpiryRequest(expiryDate: picked.map { LocalDay.string(from: $0.firstDay()) })
    }

    private enum CodingKeys: String, CodingKey { case expiryDate }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(expiryDate, forKey: .expiryDate)
    }
}
