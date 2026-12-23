import Foundation

// The product detail's small signals (docs/design/boards/Main.dc.html).

/// A lot's unit cost against the lot that leaves before it: up is bad (▲), down is good (▼).
public struct LotCostDelta: Equatable, Sendable {
    public let text: String
    public let tone: Tone

    public init(text: String, tone: Tone) {
        self.text = text
        self.tone = tone
    }

    public static func between(previous: String?, cost: String) -> LotCostDelta? {
        guard let before = previous.flatMap({ Decimal(string: $0) }), let now = Decimal(string: cost) else { return nil }
        let difference = now - before
        guard abs(difference) >= Decimal(string: "0.005")! else { return nil }
        let amount = abs(difference).formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")))
        return difference > 0 ? LotCostDelta(text: "▲ \(amount)", tone: .critical)
                              : LotCostDelta(text: "▼ \(amount)", tone: .positive)
    }
}

/// Units on the shelf and no sale in over 30 days.
public enum StaleStock {
    public static func isStale(quantity: Int, lastSoldAt: Date?, now: Date = Date()) -> Bool {
        guard quantity > 0, let lastSoldAt else { return false }
        return Int(now.timeIntervalSince(lastSoldAt) / 86_400) > 30
    }
}
