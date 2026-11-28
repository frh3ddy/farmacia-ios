import Foundation

// MARK: - Por pagar list (S21 step 9)
//
// What the Por pagar card shows: the store's bills then the general ones (D8),
// minus what was snoozed, with its header and the Square notice. The view model
// fetches; this decides.

public struct DueList: Sendable {
    public let rows: [DueRow]
    public let header: DueHeader
    public let showsSquareNotice: Bool
    private let occurrences: [String: UpcomingExpense]
    private let rules: [String: RecurringRule]

    public static func make(store: [UpcomingExpense], general: [UpcomingExpense], rules: [RecurringRule], payrollUnavailable: Bool,
                            snoozes: Snoozes, storeName: String, today: StoreDay, now: Date) -> DueList {
        let byRule = Dictionary(rules.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let visible = snoozes.visible(store + general, now: now, id: \.id)
        let made = visible.map { DueRow.make($0, rule: byRule[$0.ruleId], storeName: storeName, today: today, unavailable: payrollUnavailable) }
        let ordered = DueHeader.ordered(made)
        return DueList(
            rows: ordered,
            header: DueHeader.make(rows: ordered, hasRules: !rules.isEmpty),
            showsSquareNotice: payrollUnavailable,
            occurrences: Dictionary(visible.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            rules: byRule)
    }

    public func occurrence(id: String) -> UpcomingExpense? { occurrences[id] }

    public func rule(for occurrenceId: String) -> RecurringRule? {
        occurrences[occurrenceId].flatMap { rules[$0.ruleId] }
    }
}
