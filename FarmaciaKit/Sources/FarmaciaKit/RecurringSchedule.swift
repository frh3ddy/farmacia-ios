import Foundation

// MARK: - Se repite (S23 step 2, D1, D2)
//
// The editor's schedule: what each frequency asks for, the startDate the API needs
// (the first due date on or after today), the rule line, "Próximo" and the warning
// when a schedule change drops overdue dates. Today is injected (store clock).

/// One field of a POST/PUT /expenses/recurring body. `null` clears (vendor, remindDaysBefore) or makes a rule general.
public enum RecurringBodyValue: Equatable, Sendable, Encodable {
    case text(String), int(Int), money(Decimal), flag(Bool), null

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .text(let v): try c.encode(v)
        case .int(let v): try c.encode(v)
        case .money(let v): try c.encode(v)
        case .flag(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
}

public typealias RecurringRuleBody = [String: RecurringBodyValue]

public struct RecurringSchedule: Equatable, Sendable {
    public var freq: RecurringFrequency
    /// Mensual (and the day of Cada 2 meses and Anual, set with `setNextPayment`).
    public var dayOfMonth: Int
    /// Semanal: 0 = domingo … 6.
    public var weekday: Int
    /// Quincenal: "Primer pago". Its weekday is the payday.
    public var firstPayment: StoreDay
    /// Cada 2 meses and Anual: "Próximo pago", which picks the months.
    public private(set) var nextPayment: StoreDay

    /// "Nuevo": Mensual on today's day; Semanal lunes; Quincenal from the next lunes; Próximo pago a month from today.
    public static func new(today: StoreDay) -> RecurringSchedule {
        let monday = today.adding(days: (1 - today.weekday + 7) % 7)
        return RecurringSchedule(freq: .monthly, dayOfMonth: today.day, weekday: 1, firstPayment: monday,
                                 nextPayment: RecurrenceDates.inMonth(today, 1, today.day))
    }

    public init(freq: RecurringFrequency, dayOfMonth: Int, weekday: Int, firstPayment: StoreDay, nextPayment: StoreDay) {
        self.freq = freq
        self.dayOfMonth = dayOfMonth
        self.weekday = weekday
        self.firstPayment = firstPayment
        self.nextPayment = nextPayment
    }

    /// An existing rule, with its next due date on or after today as Primer pago / Próximo pago.
    public init(rule: RecurringRule, today: StoreDay) {
        self = .new(today: today)
        freq = rule.freq
        if let day = rule.dayOfMonth { dayOfMonth = day }
        if let day = rule.weekday { weekday = day }
        guard let next = Self.ruleDates(rule, today: today, count: 1).first else { return }
        switch freq {
        case .biweekly: firstPayment = next
        case .bimonthly, .yearly: nextPayment = next
        default: break
        }
    }

    public mutating func setNextPayment(_ day: StoreDay) {
        nextPayment = day
        dayOfMonth = day.day
    }

    /// "Próximo pago" = the first date on or after today on `dayOfMonth` (keeps `dayOfMonth`, even 29–31).
    public mutating func alignNextPayment(today: StoreDay) {
        nextPayment = RecurrenceDates.dueDates(freq: .monthly, dayOfMonth: dayOfMonth, weekday: nil, start: today,
                                               until: today.adding(days: 62)).first ?? today
    }

    public var isWeekly: Bool { freq == .weekly || freq == .biweekly }

    /// "En meses más cortos, el último día".
    public var showsShortMonthHint: Bool { freq == .monthly && dayOfMonth >= 29 }

    private var payday: Int { freq == .biweekly ? firstPayment.weekday : weekday }

    /// The due dates from the first one on or after today.
    public func dueDates(today: StoreDay, count: Int) -> [StoreDay] {
        let anchor: StoreDay = switch freq {
        case .biweekly: firstPayment
        case .bimonthly, .yearly: StoreDay(year: nextPayment.year, month: nextPayment.month, day: 1)
        default: today
        }
        let until = max(today, anchor).adding(days: 800)
        let all = RecurrenceDates.dueDates(freq: freq, dayOfMonth: isWeekly ? nil : dayOfMonth, weekday: isWeekly ? payday : nil,
                                           start: anchor, until: until)
        return Array(all.lazy.filter { $0 >= today }.prefix(count))
    }

    /// The first due date on or after today: what a new or rescheduled rule sends as `startDate`.
    public func startDate(today: StoreDay) -> StoreDay { dueDates(today: today, count: 1).first ?? today }

    /// "Mensual · día 1", "Quincenal · cada lunes", "Anual · 25 mar".
    public var line: String {
        let wd = StoreDay.weekdayNames[payday]
        switch freq {
        case .weekly: return "Semanal · cada \(wd)"
        case .biweekly: return "Quincenal · cada \(wd)"
        case .monthly: return "Mensual · día \(dayOfMonth)"
        case .bimonthly: return "Cada 2 meses · día \(dayOfMonth)"
        case .yearly: return "Anual · \(RecurrenceDates.inMonth(nextPayment, 0, dayOfMonth).shortText)"
        case .unknown: return ""
        }
    }

    /// "martes 1 de diciembre"; "hoy, sábado 28 de noviembre".
    public func nextLong(today: StoreDay) -> String {
        let day = startDate(today: today)
        return (day == today ? "hoy, " : "") + day.fullText
    }

    /// The schedule part of the body: freq, the day field and startDate.
    public func fields(today: StoreDay) -> RecurringRuleBody {
        var body: RecurringRuleBody = ["freq": .text(freq.rawValue), "startDate": .text(startDate(today: today).string)]
        if isWeekly { body["weekday"] = .int(payday) } else { body["dayOfMonth"] = .int(dayOfMonth) }
        return body
    }

    /// Whether this schedule falls on other days than the rule's (compared on the next few due dates).
    public func changed(from rule: RecurringRule, today: StoreDay) -> Bool {
        freq != rule.freq || dueDates(today: today, count: 3) != Self.ruleDates(rule, today: today, count: 3)
    }

    /// D2: a changed schedule drops the old schedule's unpaid dates from Por pagar.
    public func warning(from rule: RecurringRule, overdue: Int, today: StoreDay) -> String? {
        guard overdue > 0, changed(from: rule, today: today) else { return nil }
        if overdue == 1 {
            return "Tiene 1 pago vencido en Por pagar. Al cambiar el día deja de aparecer: págalo antes si ya se pagó."
        }
        return "Tiene \(overdue) pagos vencidos en Por pagar. Al cambiar el día dejan de aparecer: págalos antes si ya se pagaron."
    }

    /// A rule's own due dates on or after today (the server's schedule, from its startDate).
    static func ruleDates(_ rule: RecurringRule, today: StoreDay, count: Int) -> [StoreDay] {
        let start = rule.startDate ?? today
        let all = RecurrenceDates.dueDates(freq: rule.freq, dayOfMonth: rule.dayOfMonth, weekday: rule.weekday,
                                           start: start, until: max(today, start).adding(days: 800))
        return Array(all.lazy.filter { $0 >= today }.prefix(count))
    }
}

extension StoreDay {
    /// "martes 1 de diciembre".
    public var fullText: String { "\(weekdayText) \(day) de \(MonthYear.monthNames[month - 1].lowercased())" }
}
