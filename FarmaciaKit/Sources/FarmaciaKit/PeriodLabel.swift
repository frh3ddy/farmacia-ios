import Foundation

/// How Inicio names the period its figures cover: "Diciembre va al jueves 24."
public struct PeriodLabel: Equatable, Sendable {
    public let text: String
    /// "diciembre" for the current month: the only period with a note of what's still unpaid.
    public let unpaidMonth: String?
    private let isRunning: Bool

    /// The line under Inicio's title.
    public var intro: String { isRunning ? "Los números cambian con cada venta." : "Este periodo ya terminó." }

    public init(_ period: DashboardPeriod, now: Date = Date(), calendar: Calendar = .current) {
        func month(_ date: Date) -> String { date.formatted(Self.style(calendar).month(.wide)) }
        /// "jueves 24"
        func day(_ date: Date) -> String {
            "\(date.formatted(Self.style(calendar).weekday(.wide))) \(calendar.component(.day, from: date))"
        }
        func dayAndMonth(_ date: Date) -> String { "\(day(date)) de \(month(date))" }

        let (first, last) = period.dates(now: now, calendar: calendar)
        let text: String
        switch period {
        case .today, .yesterday: text = dayAndMonth(last)
        case .thisWeek, .lastWeek:
            if calendar.isDate(first, inSameDayAs: last) {
                text = dayAndMonth(last)
            } else {
                let isOneMonth = calendar.isDate(first, equalTo: last, toGranularity: .month)
                text = "Del \(isOneMonth ? day(first) : dayAndMonth(first)) al \(dayAndMonth(last))"
            }
        case .thisMonth: text = "\(month(last)) va al \(day(last))"
        case .lastMonth:
            let isThisYear = calendar.isDate(last, equalTo: now, toGranularity: .year)
            text = "\(month(last))\(isThisYear ? "" : " de \(calendar.component(.year, from: last))") completo"
        case .thisYear: text = "\(calendar.component(.year, from: last)) va al \(dayAndMonth(last))"
        }
        self.text = text.prefix(1).uppercased() + text.dropFirst()
        unpaidMonth = period == .thisMonth ? month(last) : nil
        isRunning = calendar.isDate(last, inSameDayAs: now)
    }

    private static func style(_ calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(locale: Locale(identifier: "es_MX"), calendar: calendar, timeZone: calendar.timeZone)
    }
}
