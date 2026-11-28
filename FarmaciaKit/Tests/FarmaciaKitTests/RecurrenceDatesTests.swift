import Foundation
import Testing
@testable import FarmaciaKit

private func day(_ s: String) -> StoreDay { StoreDay(s)! }
private func strings(_ days: [StoreDay]) -> [String] { days.map(\.string) }

// Cases from ops recurring-occurrence.spec.ts (dueDates).
struct RecurrenceDatesTests {
    @Test("given a monthly rule on the 31st, should clamp each due date to the month's end")
    func clamp() {
        let days = RecurrenceDates.dueDates(freq: .monthly, dayOfMonth: 31, weekday: nil, start: day("2027-01-31"), until: day("2027-04-30"))
        #expect(strings(days) == ["2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30"])
    }

    @Test("given a monthly rule on the 1st starting on the 20th, should start at the first due date on or after")
    func firstOnOrAfter() {
        let days = RecurrenceDates.dueDates(freq: .monthly, dayOfMonth: 1, weekday: nil, start: day("2026-11-20"), until: day("2027-01-15"))
        #expect(strings(days) == ["2026-12-01", "2027-01-01"])
    }

    @Test("given an until before the start, should give no dates")
    func beforeStart() {
        #expect(RecurrenceDates.dueDates(freq: .monthly, dayOfMonth: 1, weekday: nil, start: day("2026-12-01"), until: day("2026-11-30")).isEmpty)
    }

    @Test("given bimonthly on the 15th from December, should fall every second month")
    func bimonthly() {
        let days = RecurrenceDates.dueDates(freq: .bimonthly, dayOfMonth: 15, weekday: nil, start: day("2026-12-15"), until: day("2027-05-01"))
        #expect(strings(days) == ["2026-12-15", "2027-02-15", "2027-04-15"])
    }

    @Test("given yearly on 29 February, should fall on the 28th in other years")
    func yearly() {
        let days = RecurrenceDates.dueDates(freq: .yearly, dayOfMonth: 29, weekday: nil, start: day("2028-02-29"), until: day("2030-03-01"))
        #expect(strings(days) == ["2028-02-29", "2029-02-28", "2030-02-28"])
    }

    @Test("given weekly on Saturdays from a Monday, should fall on each Saturday")
    func weekly() {
        let days = RecurrenceDates.dueDates(freq: .weekly, dayOfMonth: nil, weekday: 6, start: day("2026-11-23"), until: day("2026-12-12"))
        #expect(strings(days) == ["2026-11-28", "2026-12-05", "2026-12-12"])
    }

    @Test("given biweekly on Mondays from a Monday, should fall every other Monday")
    func biweekly() {
        let days = RecurrenceDates.dueDates(freq: .biweekly, dayOfMonth: nil, weekday: 1, start: day("2026-11-23"), until: day("2026-12-21"))
        #expect(strings(days) == ["2026-11-23", "2026-12-07", "2026-12-21"])
    }
}
