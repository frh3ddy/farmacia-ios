import Foundation
import Testing
@testable import FarmaciaKit

struct ExpiryTests {
    let mx = TimeZone(identifier: "America/Mexico_City")!
    // Lot entered as expiring 2026-11-15 → API stores and returns midnight UTC.
    let expiry = ISO8601DateFormatter().date(from: "2026-11-15T00:00:00Z")!

    func mxTime(_ s: String) -> Date {
        let f = ISO8601DateFormatter()
        f.timeZone = mx
        return f.date(from: s)!
    }

    @Test("given 6:30pm the evening before the expiry day, should not be expired yet")
    func eveningBeforeIsNotExpired() {
        let now = mxTime("2026-11-14T18:30:00-06:00")
        #expect(Expiry.daysUntil(expiry, now: now, timeZone: mx) == 1)
        #expect(!(Expiry.tone(daysUntil: Expiry.daysUntil(expiry, now: now, timeZone: mx)) == .critical))
    }

    @Test("given just after midnight on the expiry day, should be expired")
    func expiryDayIsExpired() {
        let now = mxTime("2026-11-15T00:10:00-06:00")
        #expect(Expiry.daysUntil(expiry, now: now, timeZone: mx) == 0)
        #expect((Expiry.tone(daysUntil: Expiry.daysUntil(expiry, now: now, timeZone: mx)) == .critical))
    }

    @Test("given 11pm two days before, should count calendar days, not 24h blocks")
    func countsCalendarDays() {
        #expect(Expiry.daysUntil(expiry, now: mxTime("2026-11-13T23:00:00-06:00"), timeZone: mx) == 2)
    }

    @Test("given a past expiry, should be negative days and expired")
    func past() {
        let now = mxTime("2026-11-20T09:00:00-06:00")
        #expect(Expiry.daysUntil(expiry, now: now, timeZone: mx) == -5)
        #expect((Expiry.tone(daysUntil: Expiry.daysUntil(expiry, now: now, timeZone: mx)) == .critical))
    }

    @Test("given either stored form of a Nov 15 expiry, should land on the same day",
          arguments: ["2026-11-15T00:00:00Z", "2026-11-15T18:00:00Z"]) // legacy UTC midnight; Mexico City noon (parseBusinessDate)
    func bothStoredForms(stored: String) {
        let stored = ISO8601DateFormatter().date(from: stored)!
        let now = mxTime("2026-11-14T20:00:00-06:00")
        #expect(Expiry.daysUntil(stored, now: now, timeZone: mx) == 1)
        #expect(Expiry.display(stored, locale: Locale(identifier: "es_MX")) == "15 nov 2026")
    }

    @Test("given a Nov 15 expiry on a Mexico City device, should display Nov 15, not Nov 14")
    func displaysStoredDay() {
        #expect(Expiry.display(expiry, locale: Locale(identifier: "es_MX")) == "15 nov 2026")
    }

    @Test("given a 90-day window, should include the 90th day and exclude the 91st",
          arguments: [("2026-08-17T12:00:00-06:00", true), ("2026-08-16T12:00:00-06:00", false)])
    func warningWindow(now: String, expected: Bool) {
        let days = Expiry.daysUntil(expiry, now: mxTime(now), timeZone: mx)
        #expect((Expiry.tone(daysUntil: days) == .caution) == expected)
    }
}

/// Expiry status as a tone, so screens don't pick red/orange or the 90-day cutoff themselves.
struct ExpiryToneTests {
    @Test("given a lot that expired yesterday, should be critical")
    func pastIsCritical() { #expect(Expiry.tone(daysUntil: -1) == .critical) }

    @Test("given the expiry day itself, should be critical (expired from the start of the day)")
    func todayIsCritical() { #expect(Expiry.tone(daysUntil: 0) == .critical) }

    @Test("given 90 days left, should be caution")
    func withinNinetyIsCaution() { #expect(Expiry.tone(daysUntil: 90) == .caution) }

    @Test("given 91 days left, should be neutral")
    func laterIsNeutral() { #expect(Expiry.tone(daysUntil: 91) == .neutral) }
}

extension ExpiryTests {
    @Test("given any phone language, should show the expiry day in Spanish")
    func spanishByDefault() {
        #expect(Expiry.display(ISO8601DateFormatter().date(from: "2027-01-01T18:00:00Z")!) == "1 ene 2027")
    }
}

/// A lot's expiry in words: the month on the box, never a count of days.
struct ExpiryWordsTests {
    private let mx = TimeZone(identifier: "America/Mexico_City")!
    private func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

    @Test("given an expiry on 28 Dec 2026, should say its month; the year only past six months and in another year",
          arguments: [("2027-01-01", "vence en enero"), ("2027-06-01", "vence en junio"), ("2027-07-01", "vence en julio de 2027"), ("2028-02-01", "vence en febrero de 2028"),
                      ("2026-12-01", "vence este mes"), ("2026-12-31", "vence este mes"), ("2026-12-20", "venció este mes"), ("2026-02-01", "venció en febrero"),
                      ("2025-12-01", "venció en diciembre de 2025")])
    func words(day: String, expected: String) {
        #expect(Expiry.when(at("\(day)T18:00:00Z"), now: at("2026-12-28T18:00:00Z"), timeZone: mx) == expected)
    }

    @Test("given either stored form, late in the evening, should keep the box's month and the store's day", arguments: ["2027-01-01T18:00:00Z", "2027-01-01T00:00:00Z"])
    func storedForms(expiry: String) {
        #expect(Expiry.when(at(expiry), now: at("2027-01-01T05:30:00Z"), timeZone: mx) == "vence en enero")
        #expect(Expiry.when(at(expiry), now: at("2027-01-01T06:30:00Z"), timeZone: mx) == "vence este mes")
    }

    @Test("should agree in number, and start a line with a capital")
    func forms() {
        let now = at("2026-12-28T18:00:00Z")
        #expect(Expiry.when(at("2027-01-01T18:00:00Z"), now: now, timeZone: mx, plural: true) == "vencen en enero")
        #expect(Expiry.when(at("2026-11-01T18:00:00Z"), now: now, timeZone: mx, plural: true) == "vencieron en noviembre")
        #expect(Expiry.line(at("2027-01-01T18:00:00Z"), now: now, timeZone: mx) == "Vence en enero")
    }

    @Test("given a lot of 1 January, should say in words that it has to come off the shelf from that day, all month",
          arguments: [("2027-01-01T05:30:00Z", "vence en enero"), ("2027-01-01T06:30:00Z", "vence este mes · por retirar"),
                      ("2027-01-20T18:00:00Z", "vence este mes · por retirar"), ("2027-02-03T18:00:00Z", "venció en enero · por retirar")])
    func lotStatus(now: String, expected: String) {
        #expect(Expiry.lotStatus(at("2027-01-01T18:00:00Z"), now: at(now), timeZone: mx) == expected)
        #expect(Expiry.line(at("2027-01-01T18:00:00Z"), now: at(now), timeZone: mx).lowercased() == expected)
    }

    @Test("given only the server's day count, should say the same month", arguments: [(3, "vence este mes"), (4, "vence en enero"), (35, "vence en febrero")])
    func fromDays(days: Int, expected: String) {
        #expect(Expiry.when(daysUntil: days, now: at("2026-12-28T18:00:00Z"), timeZone: mx) == expected)
        #expect(Expiry.when(daysUntil: days, now: at("2026-12-29T05:30:00Z"), timeZone: mx) == expected) // 28 Dec, 23:30
    }

    @Test("should show the month as on the box")
    func month() { #expect(Expiry.month(at("2027-06-01T00:00:00Z")) == "jun 2027") }

    @Test("given a lot saved on the 1st, should count as expired from that day, not the day after",
          arguments: [("2026-12-31T18:00:00Z", false), ("2027-01-01T18:00:00Z", true), ("2027-01-02T18:00:00Z", true)])
    func expiredFromItsDay(now: String, expired: Bool) {
        let read = ISO8601DateFormatter()
        #expect(Expiry.isExpired(read.date(from: "2027-01-01T18:00:00Z")!, now: read.date(from: now)!,
                                 timeZone: TimeZone(identifier: "America/Mexico_City")!) == expired)
    }
}
