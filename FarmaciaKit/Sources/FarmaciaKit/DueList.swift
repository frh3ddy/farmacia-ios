import Foundation

// MARK: - Por pagar list (S21 step 9) — stub

public struct DueList: Sendable {
    public let rows: [DueRow]
    public let header: DueHeader
    public let showsSquareNotice: Bool

    public static func make(store: [UpcomingExpense], general: [UpcomingExpense], rules: [RecurringRule], payrollUnavailable: Bool,
                            snoozes: Snoozes, storeName: String, today: StoreDay, now: Date) -> DueList {
        DueList(rows: [], header: DueHeader.make(rows: [], hasRules: true), showsSquareNotice: false)
    }

    public func occurrence(id: String) -> UpcomingExpense? { nil }
    public func rule(for occurrenceId: String) -> RecurringRule? { nil }
}
