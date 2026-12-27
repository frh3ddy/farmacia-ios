import Foundation

// MARK: - Expense requests (S21 step 8)
//
// Query strings and response envelopes for the expense endpoints in ops
// (`expense.controller.ts`, `recurring-expense.controller.ts`). The app's
// `APIEndpoint` supplies the path and verb, these supply what goes after the `?`.

public enum ExpenseQuery {
    /// The API's largest page. Its default is 100, which a busy month can exceed.
    public static let maxRows = 500
    /// The API's limit. A month's part of a bill can be due up to a year later.
    public static let farthestDays = 366

    /// GET /expenses/upcoming
    public static func upcoming(locationId: String?, general: Bool = false, days: Int = 30) -> [String: String] {
        scope(locationId, general).merging(["days": String(days)]) { $1 }
    }

    /// GET /expenses for one calendar month (the API keeps expenses whose period overlaps it).
    public static func month(_ month: MonthYear, locationId: String?, general: Bool = false) -> [String: String] {
        let days = month.days
        return scope(locationId, general).merging([
            "startDate": days.lowerBound.string, "endDate": days.upperBound.string, "limit": String(maxRows),
        ]) { $1 }
    }

    /// GET /expenses/recurring
    public static func rules(locationId: String?, general: Bool = false) -> [String: String] {
        scope(locationId, general)
    }

    /// POST path for paying one occurrence. The id is "<ruleId>:<dueDate>", colon and all.
    public static func payPath(occurrenceId: String) -> String { "/expenses/upcoming/\(occurrenceId)/pay" }

    static func scopeQuery(_ locationId: String?, _ general: Bool) -> [String: String] { scope(locationId, general) }

    private static func scope(_ locationId: String?, _ general: Bool) -> [String: String] {
        if general { return ["scope": "general"] }
        return locationId.map { ["locationId": $0] } ?? [:]
    }
}

extension [UpcomingExpense] {
    /// Por pagar: overdue ones and those of the next 30 days.
    public func dueSoon(today: StoreDay) -> Self { filter { today.days(until: $0.dueDate) <= 30 } }
}

public struct ExpenseListEnvelope: Decodable, Sendable { public let data: [ExpenseRecord] }
public struct RecurringRulesEnvelope: Decodable, Sendable { public let data: [RecurringRule] }
public struct PayResponse: Decodable, Sendable {
    public struct Booked: Decodable, Sendable { public let expenses: [ExpenseRecord] }
    public let data: Booked
}
