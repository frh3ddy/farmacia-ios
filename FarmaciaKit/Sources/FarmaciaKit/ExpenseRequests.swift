import Foundation

// MARK: - Expense requests (S21 step 8) — stub

public enum ExpenseQuery {
    public static func upcoming(locationId: String?, general: Bool = false, days: Int = 30) -> [String: String] { [:] }
    public static func month(_ month: MonthYear, locationId: String?, general: Bool = false) -> [String: String] { [:] }
    public static func rules(locationId: String?, general: Bool = false) -> [String: String] { [:] }
    public static func payPath(occurrenceId: String) -> String { "" }
}

public struct ExpenseListEnvelope: Decodable, Sendable { public let data: [ExpenseRecord] }
public struct RecurringRulesEnvelope: Decodable, Sendable { public let data: [RecurringRule] }
public struct PayResponse: Decodable, Sendable {
    public struct Booked: Decodable, Sendable { public let expenses: [ExpenseRecord] }
    public let data: Booked
}
