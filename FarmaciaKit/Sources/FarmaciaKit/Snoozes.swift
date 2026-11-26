import Foundation

// MARK: - Snoozes (S21 step 7)
//
// "Recordarme mañana" (D3): the occurrence is hidden from Por pagar until 9:00
// the next day on the store clock. Keyed by occurrence id ("<ruleId>:<dueDate>"),
// so the rule's next occurrence isn't affected. Kept on this phone only.

public struct Snoozes: Codable, Equatable, Sendable {
    private var wakes: [String: Date] = [:]

    public init() {}

    /// Hides `occurrenceId` until 9:00 tomorrow, store time.
    public mutating func snooze(_ occurrenceId: String, now: Date) {
        wakes[occurrenceId] = Self.nineTomorrow(after: now)
    }

    public func isHidden(_ occurrenceId: String, now: Date) -> Bool {
        wakes[occurrenceId].map { now < $0 } ?? false
    }

    public func wakeDate(of occurrenceId: String) -> Date? { wakes[occurrenceId] }

    /// Forgets snoozes that have ended.
    public mutating func prune(now: Date) {
        wakes = wakes.filter { now < $0.value }
    }

    public static func toast(for name: String) -> String { "Te recordamos \(name) mañana a las 9:00 a.m." }

    public func visible<T>(_ items: [T], now: Date, id: (T) -> String) -> [T] {
        items.filter { !isHidden(id($0), now: now) }
    }

    private static func nineTomorrow(after now: Date) -> Date {
        let today = StoreDay.today(now: now)
        let tomorrow = today.adding(days: 1)
        return storeCalendar.date(from: DateComponents(year: tomorrow.year, month: tomorrow.month, day: tomorrow.day, hour: 9)) ?? now
    }

    private static let storeCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        return calendar
    }()
}
