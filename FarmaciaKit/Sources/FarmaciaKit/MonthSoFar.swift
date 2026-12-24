import Foundation

/// Inicio's month: "Noviembre va al lunes 23."
public struct MonthSoFar: Equatable, Sendable {
    /// "noviembre"
    public let name: String
    /// "lunes 23"
    private let day: String

    public init(_ date: Date = Date(), calendar: Calendar = .current) {
        var style = Date.FormatStyle(locale: Locale(identifier: "es_MX"), calendar: calendar, timeZone: calendar.timeZone)
        style.capitalizationContext = .middleOfSentence
        name = date.formatted(style.month(.wide))
        day = "\(date.formatted(style.weekday(.wide))) \(calendar.component(.day, from: date))"
    }

    private var title: String { name.prefix(1).uppercased() + name.dropFirst() }
    public var intro: String { "\(title) va al \(day). Los números cambian con cada venta." }
    public var through: String { "\(title), al \(day)" }
}
