import Foundation
import FarmaciaKit

// MARK: - Snooze store (S21, D3)
//
// "Recordarme mañana": keeps FarmaciaKit's `Snoozes` on this phone; `PaymentReminderCenter` sends the reminder.
// Without permission the bill is still hidden until 9:00 and the toast says so.

@MainActor
final class SnoozeStore {
    static let shared = SnoozeStore()

    private let defaults: UserDefaults
    private let key = "gastos.snoozes"
    private(set) var snoozes: Snoozes

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        snoozes = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Snoozes.self, from: $0) } ?? Snoozes()
        snoozes.prune(now: .now)
    }

    /// Hides `occurrenceId` until tomorrow 9:00. True when a reminder is scheduled too.
    func snooze(_ occurrenceId: String, name: String) async -> Bool {
        snoozes.snooze(occurrenceId, now: .now)
        defaults.set(try? JSONEncoder().encode(snoozes), forKey: key)
        guard let wake = snoozes.wakeDate(of: occurrenceId) else { return false }
        return await PaymentReminderCenter.shared.snoozed(occurrenceId, name: name, until: wake)
    }
}
