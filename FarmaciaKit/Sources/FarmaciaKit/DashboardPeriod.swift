import Foundation

// MARK: - Dashboard Period
//
// Calendar periods, not rolling windows: monthly expenses (rent) and weekly
// payroll land whole in a period, so net profit doesn't jump with the window.
// Weeks run Monday–Sunday like payroll (farmacia-ops labor.service), whatever
// the device locale (es_MX calendars start on Sunday). Days are inclusive
// YYYY-MM-DD, which the API reads as whole Mexico City days.

public enum DashboardPeriod: CaseIterable, Sendable {
    case today
    case yesterday
    case thisWeek
    case lastWeek
    case thisMonth
    case lastMonth
    case thisYear

    public static let `default`: DashboardPeriod = .thisMonth

    public var displayName: String {
        switch self {
        case .today: return "Hoy"
        case .yesterday: return "Ayer"
        case .thisWeek: return "Esta semana"
        case .lastWeek: return "Semana pasada"
        case .thisMonth: return "Este mes"
        case .lastMonth: return "Mes pasado"
        case .thisYear: return "Este año"
        }
    }

    /// The first and last day of the period, inclusive, in the calendar's time zone.
    public func days(now: Date = Date(), calendar: Calendar = .current) -> (start: String, end: String) {
        let (first, last) = dates(now: now, calendar: calendar)
        return (LocalDay.string(from: first, timeZone: calendar.timeZone), LocalDay.string(from: last, timeZone: calendar.timeZone))
    }

    /// The first and last day, as dates in `calendar`'s time zone.
    public func dates(now: Date = Date(), calendar: Calendar = .current) -> (first: Date, last: Date) {
        var cal = calendar
        cal.firstWeekday = 2 // Monday
        let today = cal.startOfDay(for: now)

        func adding(_ component: Calendar.Component, _ value: Int, to date: Date) -> Date {
            cal.date(byAdding: component, value: value, to: date) ?? date
        }
        func start(of component: Calendar.Component) -> Date {
            cal.dateInterval(of: component, for: today)?.start ?? today
        }

        let first: Date
        let last: Date
        switch self {
        case .today:
            (first, last) = (today, today)
        case .yesterday:
            let yesterday = adding(.day, -1, to: today)
            (first, last) = (yesterday, yesterday)
        case .thisWeek:
            (first, last) = (start(of: .weekOfYear), today)
        case .lastWeek:
            let monday = start(of: .weekOfYear)
            (first, last) = (adding(.day, -7, to: monday), adding(.day, -1, to: monday))
        case .thisMonth:
            (first, last) = (start(of: .month), today)
        case .lastMonth:
            let firstOfMonth = start(of: .month)
            (first, last) = (adding(.month, -1, to: firstOfMonth), adding(.day, -1, to: firstOfMonth))
        case .thisYear:
            (first, last) = (start(of: .year), today)
        }
        return (first, last)
    }
}

// MARK: - Stepping (Inicio's strip and arrows)

extension DashboardPeriod {
    /// Raw values are saved on the phone (Ajustes, "Inicio empieza en").
    public enum Grain: String, CaseIterable, Sendable {
        case day, week, month, year

        public var name: String {
            switch self {
            case .day: "Día"
            case .week: "Semana"
            case .month: "Mes"
            case .year: "Año"
            }
        }

        public var current: DashboardPeriod {
            switch self {
            case .day: .today
            case .week: .thisWeek
            case .month: .thisMonth
            case .year: .thisYear
            }
        }
    }

    public var grain: Grain {
        switch self {
        case .today, .yesterday: .day
        case .thisWeek, .lastWeek: .week
        case .thisMonth, .lastMonth: .month
        case .thisYear: .year
        }
    }

    public var previous: DashboardPeriod? {
        switch self {
        case .today: .yesterday
        case .thisWeek: .lastWeek
        case .thisMonth: .lastMonth
        case .yesterday, .lastWeek, .lastMonth, .thisYear: nil
        }
    }

    public var next: DashboardPeriod? { self == grain.current ? nil : grain.current }
}
