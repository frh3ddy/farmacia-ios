import Foundation
import UserNotifications
import FarmaciaKit

// MARK: - Snooze store (S21, D3)
//
// "Recordarme mañana": keeps FarmaciaKit's `Snoozes` on this phone and schedules
// one local notification at 9:00 store time. Asks for notification permission the
// first time. If the person says no, the bill is still hidden until 9:00 and the
// toast says so. S25 takes the scheduling over.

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
        save()
        guard let wake = snoozes.wakeDate(of: occurrenceId) else { return false }
        return await schedule(id: occurrenceId, name: name, at: wake)
    }

    /// The bill was paid: its reminder would only nag.
    func cancel(_ occurrenceId: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationId(occurrenceId)])
    }

    /// S22 D4: one reminder for an owed one-off expense.
    @discardableResult
    func remind(id: String, name: String, at date: Date) async -> Bool {
        await schedule(id: id, name: name, at: date)
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(snoozes), forKey: key)
    }

    private func schedule(id: String, name: String, at wake: Date) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Por pagar"
        content.body = name
        content.sound = .default
        // An instant, not calendar parts: 9:00 is on the store's clock whatever the phone's time zone is.
        let request = UNNotificationRequest(
            identifier: Self.notificationId(id), content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, wake.timeIntervalSinceNow), repeats: false))
        return (try? await center.add(request)) != nil
    }

    private static func notificationId(_ occurrenceId: String) -> String { "gastos.snooze.\(occurrenceId)" }
}
