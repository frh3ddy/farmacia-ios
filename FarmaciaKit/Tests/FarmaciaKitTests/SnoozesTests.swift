import Foundation
import Testing
@testable import FarmaciaKit

// "Recordarme mañana" (D3): hide the occurrence until 9:00 tomorrow on the store clock.

private func instant(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

// Mexico City is UTC-6 all year (ops business-date.ts).
private let mon2200 = instant("2026-11-24T04:00:00Z")   // Mon 23 Nov 22:00 store time
private let tue0859 = instant("2026-11-24T14:59:00Z")   // Tue 24 Nov 08:59
private let tue0900 = instant("2026-11-24T15:00:00Z")   // Tue 24 Nov 09:00
private let mon1000 = instant("2026-11-23T16:00:00Z")   // Mon 23 Nov 10:00

struct SnoozesTests {
    @Test("given an occurrence snoozed on Monday, should be hidden until 9:00 Tuesday store time, then shown")
    func hiddenUntilNineTomorrow() {
        var s = Snoozes()
        s.snooze("r1:2026-11-25", now: mon1000)
        #expect(s.isHidden("r1:2026-11-25", now: mon1000))
        #expect(s.isHidden("r1:2026-11-25", now: tue0859))
        #expect(s.isHidden("r1:2026-11-25", now: tue0900) == false)
    }

    @Test("given a snooze at 22:00 store time (already the next UTC day), should still wake at 9:00 the next store day")
    func lateNight() {
        var s = Snoozes()
        s.snooze("a", now: mon2200)
        // A UTC-day implementation would say Wednesday here.
        #expect(s.wakeDate(of: "a") == tue0900)
        #expect(s.isHidden("a", now: tue0859))
        #expect(s.isHidden("a", now: tue0900) == false)
    }

    @Test("should only hide the occurrence snoozed, not others of the same rule")
    func perOccurrence() {
        var s = Snoozes()
        s.snooze("r1:2026-11-25", now: mon1000)
        #expect(s.isHidden("r1:2026-12-25", now: mon1000) == false)
        #expect(s.isHidden("r2:2026-11-25", now: mon1000) == false)
    }

    @Test("wakeDate should be 9:00 store time tomorrow, and nil for an occurrence never snoozed")
    func wake() {
        var s = Snoozes()
        s.snooze("a", now: mon1000)
        #expect(s.wakeDate(of: "a") == tue0900)
        #expect(s.wakeDate(of: "b") == nil)
    }

    @Test("given a snooze that has passed, pruning should forget it and keep the live ones")
    func prune() {
        var s = Snoozes()
        s.snooze("old", now: mon1000)
        s.snooze("late", now: tue0900)
        s.prune(now: tue0900)
        #expect(s.wakeDate(of: "old") == nil)
        #expect(s.wakeDate(of: "late") != nil)
    }

    @Test("should survive being saved and loaded")
    func roundTrip() throws {
        var s = Snoozes()
        s.snooze("a", now: mon1000)
        let back = try JSONDecoder().decode(Snoozes.self, from: JSONEncoder().encode(s))
        #expect(back.isHidden("a", now: mon1000))
        #expect(back.wakeDate(of: "a") == tue0900)
    }

    @Test("should say what the toast promises, with the occurrence's name")
    func toast() {
        #expect(Snoozes.toast(for: "Renta") == "Te recordamos Renta mañana a las 9:00 a.m.")
    }

    @Test("filtering rows should drop the hidden ones and keep the order")
    func filter() {
        var s = Snoozes()
        s.snooze("b", now: mon1000)
        #expect(s.visible(["a", "b", "c"], now: mon1000, id: { $0 }) == ["a", "c"])
        #expect(s.visible(["a", "b", "c"], now: tue0900, id: { $0 }) == ["a", "b", "c"])
    }
}
