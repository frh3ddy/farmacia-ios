import Foundation

// MARK: - La última vez (S22 step 6, D7)
//
// The newest paid expense of the picked type, as a hint and a one-tap amount.
// `LastExpenseInput` is the minimum read from GET /expenses?limit=1; the app maps its
// decoded row onto it.

public struct LastExpenseInput: Equatable, Sendable {
    public let amount: Decimal
    public let vendor: String?
    public let description: String?

    public init(amount: Decimal, vendor: String?, description: String?) {
        self.amount = amount
        self.vendor = vendor
        self.description = description
    }
}

extension ExpenseQuery {
    /// GET /expenses for the last paid one of `type` (the list is newest date first).
    public static func last(type: ExpenseCategory, locationId: String?, general: Bool = false) -> [String: String] {
        scopeQuery(locationId, general).merging(["type": type.rawValue, "isPaid": "true", "limit": "1"]) { $1 }
    }
}

extension ExpenseDraft {
    private var shownLast: LastExpenseInput? { isOffline || type == .payroll ? nil : last }

    public var lastHint: String {
        if type == .payroll { return "Calculado de Square · cámbialo si pagaste distinto" }
        guard let last = shownLast else { return "Escribe cuánto fue" }
        let vendor = last.vendor.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
        return "La última vez: \(ExpenseFormat.money(last.amount))" + (vendor.map { " a \($0)" } ?? "")
    }

    public var useLastChip: String? { shownLast.map { "Usar \(ExpenseFormat.money($0.amount))" } }

    /// Stores what the type's last expense was and fills "Qué fue" and "A quién" only where still empty.
    public mutating func applyLast(_ found: LastExpenseInput?) {
        last = found
        guard let found else { return }
        if what.trimmingCharacters(in: .whitespaces).isEmpty, let text = found.description { what = text }
        if vendor.trimmingCharacters(in: .whitespaces).isEmpty, let text = found.vendor { vendor = text }
    }

    /// The "Usar $X" chip.
    public mutating func useLast() {
        guard let last = shownLast else { return }
        amountText = AmountText.string(from: NSDecimalNumber(decimal: last.amount).doubleValue)
    }
}
