import Foundation

// MARK: - Results Range
//
// What Resultados covers: one of Inicio's periods, or "Otras fechas".

public enum ResultsRange: Equatable, Sendable {
    case period(DashboardPeriod)
    case dates(Date, Date)

    public func days(now: Date = Date(), calendar: Calendar = .current) -> (start: String, end: String) {
        switch self {
        case .period(let period): period.days(now: now, calendar: calendar)
        case .dates(let a, let b):
            (LocalDay.string(from: min(a, b), timeZone: calendar.timeZone), LocalDay.string(from: max(a, b), timeZone: calendar.timeZone))
        }
    }

    /// The same days have the same figures, however they were chosen.
    public func hasSameDays(as other: ResultsRange, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        days(now: now, calendar: calendar) == other.days(now: now, calendar: calendar)
    }

    /// Unpaid bills show only for a month (Fredy, 2026-12-24).
    public func month(now: Date = Date(), calendar: Calendar = .current) -> ResultsReading.Month? {
        guard case .period(let period) = self, period.grain == .month else { return nil }
        let style = Date.FormatStyle(locale: Locale(identifier: "es_MX"), calendar: calendar, timeZone: calendar.timeZone)
        return .init(name: period.dates(now: now, calendar: calendar).last.formatted(style.month(.wide)), isOver: period == .lastMonth)
    }
}
