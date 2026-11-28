import Foundation

// MARK: - Request bodies (S22 step 3)
//
// POST /expenses and POST /expenses/payroll (ops expense.controller.ts).
// Amounts are JSON numbers (the API refuses strings), day fields "YYYY-MM-DD".

/// The body of POST /expenses.
public struct CreateExpenseRequest: Encodable, Equatable, Sendable {
    public enum Scope: Equatable, Sendable {
        /// `locationId` left out: the session's store.
        case sessionStore
        /// `locationId: null`: a general expense (owner, accountant).
        case general
    }

    public var scope: Scope
    public var type: ExpenseCategory
    public var amount: Decimal
    public var date: StoreDay
    public var isPaid: Bool
    public var periodStart: StoreDay?
    public var periodEnd: StoreDay?
    public var description: String?
    public var vendor: String?
    public var reference: String?
    public var notes: String?
    public var clientRequestId: String

    private enum CodingKeys: String, CodingKey {
        case locationId, type, amount, date, isPaid, periodStart, periodEnd, description, vendor, reference, notes, clientRequestId
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if scope == .general { try c.encodeNil(forKey: .locationId) }
        try c.encode(type.rawValue, forKey: .type)
        try c.encode(amount, forKey: .amount)
        try c.encode(date.string, forKey: .date)
        try c.encode(isPaid, forKey: .isPaid)
        try c.encodeIfPresent(periodStart?.string, forKey: .periodStart)
        try c.encodeIfPresent(periodEnd?.string, forKey: .periodEnd)
        try c.encodeIfPresent(description, forKey: .description)
        try c.encodeIfPresent(vendor, forKey: .vendor)
        try c.encodeIfPresent(reference, forKey: .reference)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encode(clientRequestId, forKey: .clientRequestId)
    }
}

/// The body of POST /expenses/payroll. `amount` is the person's total for the week, all stores;
/// `locationId` (ops ask 25) books only that store's part.
public struct CreatePayrollRequest: Encodable, Equatable, Sendable {
    public var teamMemberId: String
    public var periodStart: StoreDay
    public var periodEnd: StoreDay
    public var amount: Decimal
    public var date: StoreDay
    public var reference: String?
    public var locationId: String?
    public var clientRequestId: String

    public init(teamMemberId: String, week: ClosedRange<StoreDay>, amount: Decimal, date: StoreDay,
                reference: String?, locationId: String? = nil, clientRequestId: String) {
        self.teamMemberId = teamMemberId
        periodStart = week.lowerBound
        periodEnd = week.upperBound
        self.amount = amount
        self.date = date
        self.reference = reference
        self.locationId = locationId
        self.clientRequestId = clientRequestId
    }

    private enum CodingKeys: String, CodingKey {
        case teamMemberId, periodStart, periodEnd, amount, date, reference, locationId, clientRequestId
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(teamMemberId, forKey: .teamMemberId)
        try c.encode(periodStart.string, forKey: .periodStart)
        try c.encode(periodEnd.string, forKey: .periodEnd)
        try c.encode(amount, forKey: .amount)
        try c.encode(date.string, forKey: .date)
        try c.encodeIfPresent(reference, forKey: .reference)
        try c.encodeIfPresent(locationId, forKey: .locationId)
        try c.encode(clientRequestId, forKey: .clientRequestId)
    }
}

extension ExpenseDraft {
    private static func clean(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// The POST /expenses body, or nil while the draft can't be saved.
    public var expenseRequest: CreateExpenseRequest? {
        guard let type, let amount else { return nil }
        let period = period
        return CreateExpenseRequest(
            scope: isEffectivelyGeneral ? .general : .sessionStore, type: type, amount: amount, date: date, isPaid: isPaid,
            periodStart: period?.start, periodEnd: period?.end, description: Self.clean(what), vendor: Self.clean(vendor),
            reference: Self.clean(reference), notes: Self.clean(notes), clientRequestId: clientRequestId)
    }
}
