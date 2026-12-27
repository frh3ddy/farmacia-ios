import Foundation

// MARK: - Corregir meses
//
// Changing the months a saved payment counts in. PUT /expenses/:id with only the dates: the amount and
// the bill it paid stay as they are.

public struct ExpensePeriodDraft: Identifiable, Sendable {
    public struct Request: Encodable, Sendable { let periodStart: String, periodEnd: String }

    public let id: String
    public let name: String
    public let amountText: String
    public var from: StoreDay
    public var to: StoreDay
    private let type: ExpenseCategory
    private let amount: Decimal
    private let original: ClosedRange<StoreDay>

    /// Nil for payroll (its week is what was worked) and for a payment without any date.
    public init?(_ record: ExpenseRecord) {
        guard record.type != .payroll, let period = record.coveredDays else { return nil }
        id = record.id
        name = record.description ?? record.type.title
        type = record.type
        amount = record.amount
        amountText = ExpenseFormat.money(record.amount)
        original = period
        from = period.lowerBound
        to = period.upperBound
    }

    public var canSave: Bool { from <= to && from...to != original }
    public var request: Request { Request(periodStart: from.string, periodEnd: to.string) }

    public var hint: String {
        guard from <= to else { return "El fin del periodo no puede ser antes del inicio." }
        let shares = ExpenseShare.byMonth(type: type, amount: amount, covering: from...to)
        let months = shares.map { MonthYear.monthNames[$0.month.month - 1].lowercased() }
        guard shares.count > 1 else { return "Cuenta completo en \(months.first ?? "")." }
        let isEven = shares.allSatisfy { $0.amount == shares[0].amount }
        let split = isEven ? "\(ExpenseFormat.money(shares[0].amount)) cada mes" : shares.map { ExpenseFormat.money($0.amount) }.joined(separator: " + ")
        return "Cuenta en \(ResultsReading.list(months)): \(split)."
    }
}
