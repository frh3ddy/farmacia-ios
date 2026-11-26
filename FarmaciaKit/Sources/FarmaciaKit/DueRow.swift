import Foundation

// MARK: - Por pagar rows (S21 step 3)
//
// One row of the Por pagar card, from an occurrence in GET /expenses/upcoming
// and its rule in GET /expenses/recurring. "Today" is injected (store clock).

public struct DueRow: Equatable, Sendable, Identifiable {
    public enum Action: Equatable, Sendable { case pay, auto, closesSunday, none }

    public struct SubLine: Equatable, Sendable {
        public let text: String
        public let amountText: String
    }

    public let id: String
    public let name: String
    public let whenText: String
    public let whenTone: Tone
    public let amountText: String
    public let amountIsMuted: Bool
    public let meta: String
    public let note: String?
    public let action: Action
    public let subLines: [SubLine]
    public let isGeneral: Bool

    public static func make(_ u: UpcomingExpense, rule: RecurringRule?, storeName: String, today: StoreDay, unavailable: Bool) -> DueRow {
        DueRow(id: u.id, name: "", whenText: "", whenTone: .neutral, amountText: "", amountIsMuted: false, meta: "x", note: "x",
               action: .none, subLines: [], isGeneral: false)
    }
}

extension StoreDay {
    public var shortText: String { "" }
    public var weekdayText: String { "" }
    public var longText: String { "" }
    public func rangeText(to end: StoreDay) -> String { "" }
}

public enum ExpenseFormat {
    public static func money(_ amount: Decimal) -> String { "" }
    public static func hours(minutes: Int) -> String { "" }
}
