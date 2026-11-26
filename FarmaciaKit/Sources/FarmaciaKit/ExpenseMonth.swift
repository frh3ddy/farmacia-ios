import Foundation

// MARK: - Month view (S21 step 5)

public struct ExpenseMonth: Sendable {
    public enum Chip: CaseIterable, Sendable { case all, payroll, rent, utilities, other }

    public struct ChipCount: Equatable, Sendable {
        public let chip: Chip
        public let label: String
        public let count: Int
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let icon: String
        public let meta: String
        public let amount: Decimal
        public let amountText: String
        public let isPaid: Bool
        public let statusText: String
        public let isRecurring: Bool
        public let isGeneral: Bool
        /// Paid this month for a later one: listed, but not in this month's totals.
        public let isAhead: Bool
        public let chip: Chip
    }

    public let month: MonthYear
    public let rows: [Row]
    public let chips: [ChipCount]
    public let paidTotal: Decimal
    public let paidText: String
    public let paidCountText: String
    public let owedTotal: Decimal
    public let owedText: String
    public let owedCountText: String
    public let generalSentence: String?
    public let showsReportsLink: Bool
    public let canGoNext: Bool
    public let title: String
    public let shortName: String
    public let emptyText: String
    public let previous: MonthYear
    public let next: MonthYear

    public func rows(for chip: Chip) -> [Row] { rows }

    public static func make(expenses: [ExpenseRecord], general: [ExpenseRecord], upcoming: [UpcomingExpense], payrollUnavailable: Bool,
                            month: MonthYear, today: StoreDay, storeName: String, canSeeGeneral: Bool) -> ExpenseMonth {
        ExpenseMonth(month: month, rows: [], chips: [], paidTotal: 1, paidText: "", paidCountText: "", owedTotal: 1, owedText: "",
                     owedCountText: "", generalSentence: "x", showsReportsLink: false, canGoNext: true, title: "", shortName: "", emptyText: "",
                     previous: month, next: month)
    }
}

extension ExpenseFormat {
    /// "NÓ" for "Nómina de Oriente": the first two letters, for the round icon.
    public static func initials(_ name: String) -> String { "?" }
}
