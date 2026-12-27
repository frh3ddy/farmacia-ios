import Foundation

// MARK: - Expense models (S21 step 1)
//
// What GET /expenses, GET /expenses/upcoming and GET /expenses/recurring send
// (ops main 4f67b12). Money is `Decimal` from the API's strings; date-only
// fields are `StoreDay`s; enums the app doesn't know yet decode as `.unknown`
// so a new server value never breaks a whole list.

// MARK: StoreDay

/// A Mexico City calendar day ("2026-11-23"). Every store runs on that clock (ops business-date.ts),
/// so day math never goes through the phone's time zone.
public struct StoreDay: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Reads "YYYY-MM-DD" or the UTC-midnight timestamp Prisma sends for a `@db.Date` column.
    public init?(_ text: String) {
        let parts = text.prefix(10).split(separator: "-", omittingEmptySubsequences: false)
        guard text.count == 10 || (text.count > 10 && text[text.index(text.startIndex, offsetBy: 10)] == "T"),
              parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), d >= 1,
              d <= StoreDay(year: y, month: m, day: 1).daysInMonth
        else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public static func < (a: StoreDay, b: StoreDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    public var string: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public var daysInMonth: Int {
        Self.calendar.range(of: .day, in: .month, for: Self.date(year: year, month: month, day: 1))?.count ?? 30
    }

    public func adding(days: Int) -> StoreDay {
        let moved = Self.calendar.date(byAdding: .day, value: days, to: Self.date(year: year, month: month, day: day))!
        let c = Self.calendar.dateComponents([.year, .month, .day], from: moved)
        return StoreDay(year: c.year!, month: c.month!, day: c.day!)
    }

    /// Whole days from this day to `other` (negative when `other` is earlier).
    public func days(until other: StoreDay) -> Int {
        let a = Self.date(year: year, month: month, day: day)
        let b = Self.date(year: other.year, month: other.month, day: other.day)
        return Self.calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// The store-clock day of an instant.
    public static func today(now: Date = Date()) -> StoreDay {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Mexico_City")!
        let c = cal.dateComponents([.year, .month, .day], from: now)
        return StoreDay(year: c.year!, month: c.month!, day: c.day!)
    }

    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private static func date(year: Int, month: Int, day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
}

extension StoreDay: Decodable {
    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let day = StoreDay(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a day: \(text)"))
        }
        self = day
    }
}

// MARK: Decoding helpers

/// A String-backed enum that decodes any value it doesn't know as `.unknown`.
protocol LenientEnum: RawRepresentable, Decodable where RawValue == String {
    static var unknown: Self { get }
}

extension LenientEnum {
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? Self.unknown
    }
}

extension KeyedDecodingContainer {
    /// Money arrives as a string ("584.07"); a bare number is accepted too.
    fileprivate func decodeMoneyIfPresent(forKey key: Key) throws -> Decimal? {
        guard contains(key), try !decodeNil(forKey: key) else { return nil }
        if let text = try? decode(String.self, forKey: key) {
            guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
                throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "Not an amount: \(text)")
            }
            return value
        }
        return Decimal(try decode(Double.self, forKey: key))
    }

    fileprivate func decodeMoney(forKey key: Key) throws -> Decimal {
        guard let value = try decodeMoneyIfPresent(forKey: key) else {
            throw DecodingError.keyNotFound(key, .init(codingPath: codingPath, debugDescription: "Missing amount"))
        }
        return value
    }

    fileprivate func decodeFlag(forKey key: Key) throws -> Bool {
        try decodeIfPresent(Bool.self, forKey: key) ?? false
    }
}

// MARK: Enums

public enum ExpenseCategory: String, CaseIterable, Sendable, LenientEnum {
    case rent = "RENT", utilities = "UTILITIES", payroll = "PAYROLL", insurance = "INSURANCE", supplies = "SUPPLIES"
    case marketing = "MARKETING", maintenance = "MAINTENANCE", taxes = "TAXES", bankFees = "BANK_FEES"
    case software = "SOFTWARE", professional = "PROFESSIONAL", other = "OTHER", unknown

    /// The types the API offers, in its order. `.unknown` is only for values read back.
    public static var allCases: [ExpenseCategory] {
        [.rent, .utilities, .payroll, .insurance, .supplies, .marketing, .maintenance, .taxes, .bankFees,
         .software, .professional, .other]
    }
}

public enum RecurringKind: String, Sendable, LenientEnum { case fixed = "FIXED", varies = "VARIES", payroll = "PAYROLL", unknown }

public enum RecurringFrequency: String, Sendable, LenientEnum {
    case weekly = "WEEKLY", biweekly = "BIWEEKLY", monthly = "MONTHLY", bimonthly = "BIMONTHLY", yearly = "YEARLY", unknown
}

public enum RecurringPeriodRule: String, Sendable, LenientEnum {
    case dueMonth = "DUE_MONTH", previousMonth = "PREVIOUS_MONTH", billMonths = "BILL_MONTHS", unknown
    /// The months of the bill, the last one being the month it's due.
    case billMonthsWithDue = "BILL_MONTHS_WITH_DUE"

    /// It covers the receipt's months, which can be changed when paying.
    public var isBill: Bool { self == .billMonths || self == .billMonthsWithDue }
}

// MARK: GET /expenses

public struct ExpenseRecord: Decodable, Identifiable, Sendable {
    public let id: String
    /// nil for a general (all-stores) expense.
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

    private enum CodingKeys: String, CodingKey {
        case id, locationId, type, amount, date, periodStart, periodEnd, teamMemberId, recurringExpenseId
        case occurrenceDate, description, vendor, isPaid, createdByName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        locationId = try c.decodeIfPresent(String.self, forKey: .locationId)
        type = try c.decodeIfPresent(ExpenseCategory.self, forKey: .type) ?? .unknown
        amount = try c.decodeMoney(forKey: .amount)
        date = try c.decodeIfPresent(String.self, forKey: .date).flatMap(Self.timestamp)
        periodStart = try c.decodeIfPresent(StoreDay.self, forKey: .periodStart)
        periodEnd = try c.decodeIfPresent(StoreDay.self, forKey: .periodEnd)
        teamMemberId = try c.decodeIfPresent(String.self, forKey: .teamMemberId)
        recurringExpenseId = try c.decodeIfPresent(String.self, forKey: .recurringExpenseId)
        occurrenceDate = try c.decodeIfPresent(StoreDay.self, forKey: .occurrenceDate)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        vendor = try c.decodeIfPresent(String.self, forKey: .vendor)
        isPaid = try c.decodeFlag(forKey: .isPaid)
        createdByName = try c.decodeIfPresent(String.self, forKey: .createdByName)
    }

    /// The API's timestamps carry milliseconds (JS toISOString); `.iso8601` would reject them.
    private static func timestamp(_ text: String) -> Date? {
        let withMillis = ISO8601DateFormatter()
        withMillis.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withMillis.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}

// MARK: GET /expenses/upcoming

public struct PayrollPerson: Decodable, Sendable {
    public enum Mode: String, Sendable, LenientEnum { case hours = "HOURS", fixed = "FIXED", unknown }

    public struct OtherStore: Decodable, Sendable {
        public let locationId: String
        public let locationName: String?
        public let minutes: Int
        public let amount: Decimal

        private enum CodingKeys: String, CodingKey { case locationId, locationName, minutes, amount }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            locationId = try c.decode(String.self, forKey: .locationId)
            locationName = try c.decodeIfPresent(String.self, forKey: .locationName)
            minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 0
            amount = try c.decodeMoney(forKey: .amount)
        }
    }

    public let teamMemberId: String
    public let name: String
    public let mode: Mode
    public let minutes: Int
    public let amount: Decimal
    /// Hourly rate; nil for fixed-salary people.
    public let rate: Decimal?
    public let otherStores: [OtherStore]

    private enum CodingKeys: String, CodingKey { case teamMemberId, name, mode, minutes, amount, rate, otherStores }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamMemberId = try c.decode(String.self, forKey: .teamMemberId)
        name = try c.decode(String.self, forKey: .name)
        mode = try c.decodeIfPresent(Mode.self, forKey: .mode) ?? .unknown
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 0
        amount = try c.decodeMoney(forKey: .amount)
        rate = try c.decodeMoneyIfPresent(forKey: .rate)
        otherStores = try c.decodeIfPresent([OtherStore].self, forKey: .otherStores) ?? []
    }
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
    /// nil when it can't be known yet (varying bills, or payroll while Square is down).
    public let amount: Decimal?
    public let amountIsEstimate: Bool
    /// Payroll breakdown; nil for other kinds and when Square is unavailable.
    public let payroll: [PayrollPerson]?
    /// Payroll only: some people were already paid this period.
    public let hasPayments: Bool?

    private enum CodingKeys: String, CodingKey {
        case id, ruleId, dueDate, overdue, autoPaid, name, type, vendor, locationId, kind, periodStart, periodEnd
        case remind, amount, amountIsEstimate, payroll, hasPayments
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        ruleId = try c.decode(String.self, forKey: .ruleId)
        dueDate = try c.decode(StoreDay.self, forKey: .dueDate)
        overdue = try c.decodeFlag(forKey: .overdue)
        autoPaid = try c.decodeFlag(forKey: .autoPaid)
        name = try c.decode(String.self, forKey: .name)
        type = try c.decodeIfPresent(ExpenseCategory.self, forKey: .type) ?? .unknown
        vendor = try c.decodeIfPresent(String.self, forKey: .vendor)
        locationId = try c.decodeIfPresent(String.self, forKey: .locationId)
        kind = try c.decodeIfPresent(RecurringKind.self, forKey: .kind) ?? .unknown
        periodStart = try c.decode(StoreDay.self, forKey: .periodStart)
        periodEnd = try c.decode(StoreDay.self, forKey: .periodEnd)
        remind = try c.decodeIfPresent(Remind.self, forKey: .remind)
        amount = try c.decodeMoneyIfPresent(forKey: .amount)
        amountIsEstimate = try c.decodeFlag(forKey: .amountIsEstimate)
        payroll = try c.decodeIfPresent([PayrollPerson].self, forKey: .payroll)
        hasPayments = try c.decodeIfPresent(Bool.self, forKey: .hasPayments)
    }
}

public struct UpcomingResponse: Decodable, Sendable {
    public let data: [UpcomingExpense]
    /// Square couldn't be reached, so payroll amounts are missing.
    public let payrollUnavailable: Bool

    private enum CodingKeys: String, CodingKey { case data, payrollUnavailable }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        data = try c.decode([UpcomingExpense].self, forKey: .data)
        payrollUnavailable = try c.decodeFlag(forKey: .payrollUnavailable)
    }
}

// MARK: GET /expenses/recurring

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
    /// The day the schedule counts from (Cada 2 meses and Anual take their months from it). nil only from old fixtures.
    public let startDate: StoreDay?
    /// 0, 1, 3 or 7 days before; nil is "Sin aviso".
    public let remindDaysBefore: Int?
    public let remindTime: String?
    /// Out of Por pagar and auto-pay until resumed (D4).
    public let paused: Bool

    private enum CodingKeys: String, CodingKey {
        case id, locationId, type, name, vendor, kind, amount, freq, dayOfMonth, weekday, periodRule, autoPaid
        case startDate, remindDaysBefore, remindTime, paused
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        locationId = try c.decodeIfPresent(String.self, forKey: .locationId)
        type = try c.decodeIfPresent(ExpenseCategory.self, forKey: .type) ?? .unknown
        name = try c.decode(String.self, forKey: .name)
        vendor = try c.decodeIfPresent(String.self, forKey: .vendor)
        kind = try c.decodeIfPresent(RecurringKind.self, forKey: .kind) ?? .unknown
        amount = try c.decodeMoneyIfPresent(forKey: .amount)
        freq = try c.decodeIfPresent(RecurringFrequency.self, forKey: .freq) ?? .unknown
        dayOfMonth = try c.decodeIfPresent(Int.self, forKey: .dayOfMonth)
        weekday = try c.decodeIfPresent(Int.self, forKey: .weekday)
        periodRule = try c.decodeIfPresent(RecurringPeriodRule.self, forKey: .periodRule) ?? .unknown
        autoPaid = try c.decodeFlag(forKey: .autoPaid)
        startDate = try c.decodeIfPresent(StoreDay.self, forKey: .startDate)
        remindDaysBefore = try c.decodeIfPresent(Int.self, forKey: .remindDaysBefore)
        remindTime = try c.decodeIfPresent(String.self, forKey: .remindTime)
        paused = try c.decodeFlag(forKey: .paused)
    }
}

// MARK: GET /expenses/payroll-config

/// One row per person, business-wide (not per store or rule). A person with no row is included, paid by hours.
public struct PayrollConfigRow: Decodable, Sendable {
    public let teamMemberId: String
    public let included: Bool
    public let mode: PayrollPerson.Mode
    /// Per pay period; FIXED only.
    public let fixedAmount: Decimal?
    public let homeLocationId: String?

    private enum CodingKeys: String, CodingKey { case teamMemberId, included, mode, fixedAmount, homeLocationId }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamMemberId = try c.decode(String.self, forKey: .teamMemberId)
        included = try c.decodeIfPresent(Bool.self, forKey: .included) ?? true
        mode = try c.decodeIfPresent(PayrollPerson.Mode.self, forKey: .mode) ?? .hours
        fixedAmount = try c.decodeMoneyIfPresent(forKey: .fixedAmount)
        homeLocationId = try c.decodeIfPresent(String.self, forKey: .homeLocationId)
    }
}

public struct PayrollConfigEnvelope: Decodable, Sendable { public let data: [PayrollConfigRow] }
