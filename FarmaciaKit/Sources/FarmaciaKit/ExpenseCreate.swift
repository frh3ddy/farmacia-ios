import Foundation

// MARK: - Nuevo gasto API (S22 step 7)
//
// Bodies and responses for POST /expenses, POST /expenses/payroll, POST /expenses/recurring,
// GET /labor/team-members and GET /labor/payroll-summary (ops expense.controller.ts,
// recurring-expense.controller.ts, labor.controller.ts). Amounts go out as JSON numbers
// (the API refuses strings) and come back as strings.

/// POST /expenses. `locationId`: `.store(id)` sends it, `.sessionStore` leaves it out, `.general` sends null.
public struct CreateExpenseBody: Encodable, Equatable, Sendable {
    public enum Scope: Equatable, Sendable { case sessionStore, store(String), general }

    public var scope: Scope
    public var type: ExpenseCategory
    public var amount: Decimal
    /// The day it was paid ("YYYY-MM-DD").
    public var date: String
    /// Both or neither.
    public var periodStart: String?
    public var periodEnd: String?
    public var isPaid: Bool
    public var paidAt: String?
    public var description: String?
    public var vendor: String?
    public var reference: String?
    public var notes: String?
    public var clientRequestId: String

    public init(scope: Scope = .sessionStore, type: ExpenseCategory, amount: Decimal, date: String,
                periodStart: String? = nil, periodEnd: String? = nil, isPaid: Bool = true, paidAt: String? = nil,
                description: String? = nil, vendor: String? = nil, reference: String? = nil, notes: String? = nil,
                clientRequestId: String = UUID().uuidString) {
        self.scope = scope; self.type = type; self.amount = amount; self.date = date
        self.periodStart = periodStart; self.periodEnd = periodEnd; self.isPaid = isPaid; self.paidAt = paidAt
        self.description = description; self.vendor = vendor; self.reference = reference; self.notes = notes
        self.clientRequestId = clientRequestId
    }

    private enum Keys: String, CodingKey {
        case locationId, type, amount, date, periodStart, periodEnd, isPaid, paidAt, description, vendor, reference, notes
        case clientRequestId
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch scope {
        case .sessionStore: break
        case .store(let id): try c.encode(id, forKey: .locationId)
        case .general: try c.encodeNil(forKey: .locationId)
        }
        try c.encode(type.rawValue, forKey: .type)
        try c.encode(amount, forKey: .amount)
        try c.encode(date, forKey: .date)
        try c.encodeIfPresent(periodStart, forKey: .periodStart)
        try c.encodeIfPresent(periodEnd, forKey: .periodEnd)
        try c.encode(isPaid, forKey: .isPaid)
        try c.encodeIfPresent(paidAt, forKey: .paidAt)
        try c.encodeIfPresent(description, forKey: .description)
        try c.encodeIfPresent(vendor, forKey: .vendor)
        try c.encodeIfPresent(reference, forKey: .reference)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encode(clientRequestId, forKey: .clientRequestId)
    }
}

/// POST /expenses/payroll. `amount` is the person's total, which the server splits by minutes per store.
public struct CreatePayrollExpenseBody: Encodable, Equatable, Sendable {
    public var teamMemberId: String
    public var periodStart: String
    public var periodEnd: String
    public var amount: Decimal
    public var date: String
    public var reference: String?
    public var clientRequestId: String

    public init(teamMemberId: String, periodStart: String, periodEnd: String, amount: Decimal, date: String,
                reference: String? = nil, clientRequestId: String = UUID().uuidString) {
        self.teamMemberId = teamMemberId; self.periodStart = periodStart; self.periodEnd = periodEnd
        self.amount = amount; self.date = date; self.reference = reference; self.clientRequestId = clientRequestId
    }
}

/// POST /expenses/recurring (owner, accountant). The general rule sends `locationId: null`.
public struct CreateRecurringRuleBody: Encodable, Equatable, Sendable {
    public var scope: CreateExpenseBody.Scope
    public var name: String
    public var type: ExpenseCategory
    public var kind: RecurringKind
    /// FIXED only.
    public var amount: Decimal?
    public var freq: RecurringFrequency
    /// 1...31 for monthly-ish rules.
    public var dayOfMonth: Int?
    /// 0...6 for WEEKLY and BIWEEKLY.
    public var weekday: Int?
    public var startDate: String
    public var periodRule: RecurringPeriodRule
    /// 0, 1, 3, 7 or nil.
    public var remindDaysBefore: Int?
    public var remindTime: String?
    public var vendor: String?

    public init(scope: CreateExpenseBody.Scope = .sessionStore, name: String, type: ExpenseCategory, kind: RecurringKind = .fixed,
                amount: Decimal? = nil, freq: RecurringFrequency, dayOfMonth: Int? = nil, weekday: Int? = nil,
                startDate: String, periodRule: RecurringPeriodRule = .dueMonth, remindDaysBefore: Int? = nil,
                remindTime: String? = nil, vendor: String? = nil) {
        self.scope = scope; self.name = name; self.type = type; self.kind = kind; self.amount = amount; self.freq = freq
        self.dayOfMonth = dayOfMonth; self.weekday = weekday; self.startDate = startDate; self.periodRule = periodRule
        self.remindDaysBefore = remindDaysBefore; self.remindTime = remindTime; self.vendor = vendor
    }

    private enum Keys: String, CodingKey {
        case locationId, name, type, kind, amount, freq, dayOfMonth, weekday, startDate, periodRule
        case remindDaysBefore, remindTime, vendor
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch scope {
        case .sessionStore: break
        case .store(let id): try c.encode(id, forKey: .locationId)
        case .general: try c.encodeNil(forKey: .locationId)
        }
        try c.encode(name, forKey: .name)
        try c.encode(type.rawValue, forKey: .type)
        try c.encode(kind.rawValue, forKey: .kind)
        try c.encodeIfPresent(amount, forKey: .amount)
        try c.encode(freq.rawValue, forKey: .freq)
        try c.encodeIfPresent(dayOfMonth, forKey: .dayOfMonth)
        try c.encodeIfPresent(weekday, forKey: .weekday)
        try c.encode(startDate, forKey: .startDate)
        try c.encode(periodRule.rawValue, forKey: .periodRule)
        try c.encodeIfPresent(remindDaysBefore, forKey: .remindDaysBefore)
        try c.encodeIfPresent(remindTime, forKey: .remindTime)
        try c.encodeIfPresent(vendor, forKey: .vendor)
    }
}

// MARK: Responses

/// POST /expenses answers `{ data: <expense> }`.
public struct CreateExpenseResponse: Decodable, Sendable { public let data: ExpenseRecord }

/// POST /expenses/payroll answers `{ data: { expenses: [...] } }`, one row per store.
public struct PayrollExpenseResponse: Decodable, Sendable {
    public struct Booked: Decodable, Sendable { public let expenses: [ExpenseRecord] }
    public let data: Booked
}

/// POST /expenses/recurring answers `{ data: <rule> }`.
public struct CreateRecurringRuleResponse: Decodable, Sendable { public let data: RecurringRule }

/// GET /labor/team-members: Square people with the open stores they're assigned to.
public struct TeamMemberRow: Decodable, Identifiable, Hashable, Sendable {
    public struct Store: Decodable, Hashable, Sendable {
        public let locationId: String
        public let locationName: String?
    }

    public let id: String
    public let displayName: String
    public let locations: [Store]

    private enum CodingKeys: String, CodingKey { case id, givenName, familyName, fullName, locations }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        let full = try c.decodeIfPresent(String.self, forKey: .fullName) ?? ""
        let given = try c.decodeIfPresent(String.self, forKey: .givenName) ?? ""
        let family = try c.decodeIfPresent(String.self, forKey: .familyName) ?? ""
        displayName = full.isEmpty ? "\(given) \(family)".trimmingCharacters(in: .whitespaces) : full
        locations = try c.decodeIfPresent([Store].self, forKey: .locations) ?? []
    }
}

public struct TeamMembersListResponse: Decodable, Sendable { public let data: [TeamMemberRow] }

/// GET /labor/payroll-summary: what a person earned in a period, store by store.
public struct PayrollWeekSummary: Decodable, Sendable {
    public struct Store: Decodable, Sendable {
        public let locationId: String?
        public let locationName: String?
        public let workedMinutes: Int
        public let cost: Decimal
    }

    public let teamMemberId: String
    public let hourlyRate: Decimal
    public let totalCost: Decimal
    public let stores: [Store]

    private enum CodingKeys: String, CodingKey { case teamMemberId, hourlyRate, totalCost, stores }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamMemberId = try c.decode(String.self, forKey: .teamMemberId)
        hourlyRate = try c.decodeIfPresent(Decimal.self, forKey: .hourlyRate) ?? 0
        totalCost = try c.decodeIfPresent(Decimal.self, forKey: .totalCost) ?? 0
        stores = try c.decodeIfPresent([Store].self, forKey: .stores) ?? []
    }
}

public struct PayrollWeekSummaryResponse: Decodable, Sendable { public let data: PayrollWeekSummary }

// MARK: Queries

public enum GastoNuevoQuery {
    /// GET /expenses for the newest expense of a type ("La última vez"). The API lists newest first.
    public static func lastExpense(type: ExpenseCategory, locationId: String?, general: Bool = false) -> [String: String] {
        var q: [String: String] = ["type": type.rawValue, "limit": "1"]
        if general { q["scope"] = "general" } else if let locationId { q["locationId"] = locationId }
        return q
    }

    /// GET /labor/payroll-summary for a whole week (or any span) of one person.
    public static func payrollSummary(teamMemberId: String, from: StoreDay, to: StoreDay, locationId: String? = nil) -> [String: String] {
        var q = ["teamMemberId": teamMemberId, "startDate": from.string, "endDate": to.string]
        if let locationId { q["locationId"] = locationId }
        return q
    }
}
