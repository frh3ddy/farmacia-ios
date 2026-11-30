import Foundation

// MARK: - Due dates (S22 step 5)
//
// A port of ops `dueDates` (recurring-occurrence.ts): every due date from `start`
// through `until`, a due date on `start` itself counting. Month steps count from
// the start month so a short month never shifts the next one; BIWEEKLY is every
// 14 days on a weekday.

public enum RecurrenceDates {
    public static func dueDates(freq: RecurringFrequency, dayOfMonth: Int?, weekday: Int?, start: StoreDay, until: StoreDay) -> [StoreDay] {
        var days: [StoreDay] = []
        switch freq {
        case .weekly, .biweekly:
            guard let weekday else { return [] }
            let step = freq == .weekly ? 7 : 14
            var due = start.adding(days: (weekday - start.weekday + 7) % 7)
            while due <= until {
                days.append(due)
                due = due.adding(days: step)
            }
        case .monthly, .bimonthly, .yearly:
            guard let dayOfMonth else { return [] }
            let step = freq == .monthly ? 1 : freq == .bimonthly ? 2 : 12
            var k = 0
            while true {
                let due = inMonth(start, k, dayOfMonth)
                if due > until { break }
                if due >= start { days.append(due) }
                k += step
            }
        case .unknown:
            break
        }
        return days
    }

    /// Day `dom` of the month `n` months after `day`'s, clamped to that month's end.
    private static func inMonth(_ day: StoreDay, _ n: Int, _ dom: Int) -> StoreDay {
        let index = day.year * 12 + (day.month - 1) + n
        let first = StoreDay(year: index / 12, month: index % 12 + 1, day: 1)
        return StoreDay(year: first.year, month: first.month, day: min(dom, first.daysInMonth))
    }
}
