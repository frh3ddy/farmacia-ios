/// Editar precio's warning (board `Precio`): a price under cost, or so far from today's that it
/// looks like a typo. It warns; it doesn't block.
public enum PriceGuard: Equatable, Sendable {
    case belowCost(Double)
    case farFromCurrent(times: Double, higher: Bool)

    public static func check(new: Double?, current: Double?, cost: Double?) -> PriceGuard? {
        guard let new, new > 0, new != current else { return nil }
        if let cost, new < cost { return .belowCost(cost) }
        guard let current, current > 0, new >= current * 3 || new <= current / 3 else { return nil }
        let higher = new >= current
        let times = higher ? new / current : current / new
        return .farFromCurrent(times: (times * 10).rounded() / 10, higher: higher)
    }
}
