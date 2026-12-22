/// Which of the start screen's recents to fetch one by one, so they show before the catalog download ends.
public enum RecentFill {
    /// `hasCost`: the rows already in hand, and whether each carries a cost.
    public static func idsToFetch(recent: [String], hasCost: [String: Bool], withCosts: Bool) -> [String] {
        recent.filter { id in
            guard let cost = hasCost[id] else { return true }
            return withCosts && !cost
        }
    }
}
