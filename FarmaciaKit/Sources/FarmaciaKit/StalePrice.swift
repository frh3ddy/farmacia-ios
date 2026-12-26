import Foundation

// MARK: - Stale Price
//
// The board's quiet line in the price card (Main): "Mismo precio desde ene 2026 · el costo subió 25% desde
// entonces". The board sets no number of months; six is ours.

public enum StalePrice {
    static let months = 6

    /// `since`: when the price last changed; nil when the server doesn't know. `costs`: every supplier's, any order.
    /// The low-margin warning wins: never both.
    public static func text(since: Date?, cost: Double?, costs: [(cost: Double, date: Date)], hasCostWarning: Bool,
                            now: Date = Date(), timeZone: TimeZone = .current) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard !hasCostWarning, let since, let cost,
              let due = calendar.date(byAdding: .month, value: months, to: since), now >= due,
              // What the product cost when the price was set. A new product's first cost is saved just after its price.
              let then = (costs.filter { $0.date <= since }.max { $0.date < $1.date }
                          ?? costs.filter { calendar.isDate($0.date, inSameDayAs: since) }.min { $0.date < $1.date })?.cost, then > 0
        else { return nil }
        let rise = ((cost / then - 1) * 100).rounded()
        guard rise >= 1 else { return nil }
        return "Mismo precio desde \(DisplayDate.shortMonth(since, timeZone: timeZone)) · el costo subió \(Int(rise))% desde entonces"
    }
}
