import Foundation

// MARK: - Expiry
//
// A lot's expiry is a calendar day. The app sends it as YYYY-MM-DD; the API
// stores it at Mexico City noon (older rows: midnight UTC). Both fall on the
// right day only when read in UTC — read in Mexico City, the legacy form lands
// at 18:00 the evening before. "Today" is the device's local day. A batch
// counts as expired from the start of its expiry day.

public enum Expiry {
    /// Calendar days from today to the expiry day (0 on the expiry day, negative after).
    public static func daysUntil(_ expiry: Date, now: Date = Date(), timeZone: TimeZone = .current) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        var local = utc
        local.timeZone = timeZone

        let expiryDay = utc.dateComponents([.year, .month, .day], from: expiry)
        let today = local.dateComponents([.year, .month, .day], from: now)
        return utc.dateComponents([.day], from: today, to: expiryDay).day ?? 0
    }

    /// Expired from the start of its expiry day, the same rule as `tone`.
    public static func isExpired(_ expiry: Date, now: Date = Date(), timeZone: TimeZone = .current) -> Bool {
        daysUntil(expiry, now: now, timeZone: timeZone) <= 0
    }

    /// The expiry day as text, e.g. "15 nov 2026".
    public static func display(_ expiry: Date, locale: Locale = MonthYear.locale) -> String {
        expiry.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: TimeZone(identifier: "UTC")!))
    }

    /// The month as printed on the box: "jun 2027".
    public static func month(_ expiry: Date) -> String { MonthYear(date: expiry, timeZone: utc).display() }

    /// "vence en enero", "vence este mes", "venció en octubre": the month on the box, never a count of days. The year
    /// only when it's another one and more than six months away. A lot is saved as the 1st of its month, so all that
    /// month it "vence este mes" though it can't be sold; only a full date already passed "venció este mes".
    public static func when(_ expiry: Date, now: Date = Date(), timeZone: TimeZone = .current, plural: Bool = false) -> String {
        let month = MonthYear(date: expiry, timeZone: utc), today = MonthYear(date: now, timeZone: timeZone)
        let ahead = month.months(since: today)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let fullDatePassed = calendar.component(.day, from: expiry) != 1 && isExpired(expiry, now: now, timeZone: timeZone)
        let past = ahead < 0 || (ahead == 0 && fullDatePassed)
        let verb = past ? (plural ? "vencieron" : "venció") : (plural ? "vencen" : "vence")
        guard ahead != 0 else { return "\(verb) este mes" }
        let year = month.year != today.year && abs(ahead) > 6 ? " de \(month.year)" : ""
        return "\(verb) en \(MonthYear.monthNames[month.month - 1].lowercased())\(year)"
    }

    /// The same from the server's day count, when the date itself isn't sent.
    static func when(daysUntil days: Int, now: Date = Date(), timeZone: TimeZone = .current, plural: Bool = false) -> String {
        var local = Calendar(identifier: .gregorian), stored = local
        local.timeZone = timeZone
        stored.timeZone = utc
        var day = local.dateComponents([.year, .month, .day], from: now)
        day.day! += days
        return when(stored.date(from: day) ?? now, now: now, timeZone: timeZone, plural: plural)
    }

    /// `when` for one lot on its own line. An expired one says so in words, not only in red: on the 1st and all that
    /// month it still "vence este mes".
    public static func lotStatus(_ expiry: Date, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        when(expiry, now: now, timeZone: timeZone) + (isExpired(expiry, now: now, timeZone: timeZone) ? " · por retirar" : "")
    }

    /// `lotStatus` at the start of a line: "Vence en enero".
    public static func line(_ expiry: Date, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        capitalized(lotStatus(expiry, now: now, timeZone: timeZone))
    }

    static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    private static let utc = TimeZone(identifier: "UTC")!

    /// Days of warning before a lot's expiry turns it to caution.
    public static let warningDays = 90

    /// Expired (from the start of the expiry day) → critical; within `warningDays` → caution.
    public static func tone(daysUntil: Int) -> Tone {
        if daysUntil <= 0 { return .critical }
        if daysUntil <= warningDays { return .caution }
        return .neutral
    }
}
