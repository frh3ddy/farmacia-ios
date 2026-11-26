import Foundation

// MARK: - Expense models (S21 step 1)
//
// What GET /expenses, GET /expenses/upcoming and GET /expenses/recurring send
// (ops main 4f67b12). Money is `Decimal` from the API's strings; date-only
// fields are `StoreDay`s; enums the app doesn't know yet decode as `.unknown`.

/// A Mexico City calendar day ("2026-11-23"). Every store runs on that clock (ops business-date.ts).
public struct StoreDay: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init?(_ text: String) { return nil }

    public static func < (a: StoreDay, b: StoreDay) -> Bool { false }
    public var string: String { "" }
    public var daysInMonth: Int { 0 }
    public func adding(days: Int) -> StoreDay { self }
    public func days(until other: StoreDay) -> Int { 0 }
    public static func today(now: Date = Date()) -> StoreDay { StoreDay(year: 0, month: 0, day: 0) }
}

public enum ExpenseCategory: String, CaseIterable, Sendable {
    case rent = "RENT", utilities = "UTILITIES", payroll = "PAYROLL", insurance = "INSURANCE", supplies = "SUPPLIES"
    case marketing = "MARKETING", maintenance = "MAINTENANCE", taxes = "TAXES", bankFees = "BANK_FEES"
    case software = "SOFTWARE", professional = "PROFESSIONAL", other = "OTHER", unknown
}

extension ExpenseCategory: Decodable {
    public init(from decoder: Decoder) throws { self = .unknown }
}

public struct ExpenseRecord: Decodable, Identifiable, Sendable {
    public let id: String
    public let locationId: String?
    public let type: ExpenseCategory
    public let amount: Decimal
    public let date: Date?
    public let periodStart: StoreDay?
    public let periodEnd: StoreDay?
    public let teamMemberId: String?
    public let recurringExpenseId: String?
    public let occurrenceDate: StoreDay?
    public let description: String?
    public let vendor: String?
    public let isPaid: Bool
    public let createdByName: String?

    public init(from decoder: Decoder) throws {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "stub"))
    }
}

public enum RecurringKind: String, Decodable, Sendable { case fixed = "FIXED", varies = "VARIES", payroll = "PAYROLL", unknown }
public enum RecurringFrequency: String, Decodable, Sendable {
    case weekly = "WEEKLY", biweekly = "BIWEEKLY", monthly = "MONTHLY", bimonthly = "BIMONTHLY", yearly = "YEARLY", unknown
}
public enum RecurringPeriodRule: String, Decodable, Sendable {
    case dueMonth = "DUE_MONTH", previousMonth = "PREVIOUS_MONTH", billMonths = "BILL_MONTHS", unknown
}

public struct PayrollPerson: Decodable, Sendable {
    public enum Mode: String, Decodable, Sendable { case hours = "HOURS", fixed = "FIXED", unknown }
    public struct OtherStore: Decodable, Sendable {
        public let locationId: String
        public let locationName: String?
        public let minutes: Int
        public let amount: Decimal
    }
    public let teamMemberId: String
    public let name: String
    public let mode: Mode
    public let minutes: Int
    public let amount: Decimal
    public let rate: Decimal?
    public let otherStores: [OtherStore]
}

public struct UpcomingExpense: Decodable, Identifiable, Sendable {
    public struct Remind: Decodable, Sendable {
        public let daysBefore: Int
        public let time: String?
    }
    public let id: String
    public let ruleId: String
    public let dueDate: StoreDay
    public let overdue: Bool
    public let autoPaid: Bool
    public let name: String
    public let type: ExpenseCategory
    public let vendor: String?
    public let locationId: String?
    public let kind: RecurringKind
    public let periodStart: StoreDay
    public let periodEnd: StoreDay
    public let remind: Remind?
    public let amount: Decimal?
    public let amountIsEstimate: Bool
    public let payroll: [PayrollPerson]?
    public let hasPayments: Bool?

    public init(from decoder: Decoder) throws {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "stub"))
    }
}

public struct UpcomingResponse: Decodable, Sendable {
    public let data: [UpcomingExpense]
    public let payrollUnavailable: Bool
}

public struct RecurringRule: Decodable, Identifiable, Sendable {
    public let id: String
    public let locationId: String?
    public let type: ExpenseCategory
    public let name: String
    public let vendor: String?
    public let kind: RecurringKind
    public let amount: Decimal?
    public let freq: RecurringFrequency
    public let dayOfMonth: Int?
    public let weekday: Int?
    public let periodRule: RecurringPeriodRule
    public let autoPaid: Bool

    public init(from decoder: Decoder) throws {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "stub"))
    }
}
