import Foundation
import UserNotifications
import FarmaciaKit

/// Schedules the phone's payment reminders (`PaymentReminders` decides which). They follow the last person who signed
/// in: they stay when the session ends, and someone else's sign-in replaces them.
@MainActor @Observable
final class PaymentReminderCenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PaymentReminderCenter()

    struct Person: Equatable {
        let id: String
        let role: StaffRole
        let storeId: String
        let storeNames: [String: String]
        /// The owner's cover both stores, so changing store changes nothing.
        var key: String { role == .owner ? "\(id)|owner" : "\(id)|\(role)|\(storeId)" }
    }

    /// A one-off expense left to pay. The server has no reminder for these, so they are kept here.
    private struct OneOff: Codable {
        let person: String
        let id: String
        let name: String
        let date: Date
    }

    private(set) var status = UNAuthorizationStatus.notDetermined
    /// A reminder was tapped; MoreView opens Gastos once there is a session.
    var opensExpenses = false
    var showsAmounts = UserDefaults.standard.bool(forKey: "avisos.montos") {
        didSet {
            UserDefaults.standard.set(showsAmounts, forKey: "avisos.montos")
            refresh()
        }
    }

    @ObservationIgnored private var person: Person?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var lastRefresh = Date.distantPast
    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private let defaults = UserDefaults.standard
    private let personKey = "avisos.persona", oneOffsKey = "avisos.gastos"

    var statusText: String {
        switch status {
        case .notDetermined: "Sin activar"
        case .denied: "Apagados en iOS"
        default: "Activados"
        }
    }

    func start() {
        center.delegate = self
        Task { await readStatus() }
    }

    func readStatus() async { status = await center.notificationSettings().authorizationStatus }

    /// Asks iOS the first time; later it only answers.
    func allow() async -> Bool {
        let isAllowed = (try? await center.requestAuthorization(options: [.alert, .sound])) == true
        await readStatus()
        return isAllowed
    }

    func follow(_ person: Person?) {
        self.person = person
        guard let person else { task?.cancel(); return }
        if defaults.string(forKey: personKey) != person.key {
            clear()
            defaults.set(person.key, forKey: personKey)
        }
        refresh()
    }

    func refresh(ifOlderThan age: TimeInterval = 0) {
        guard person != nil, Date.now.timeIntervalSince(lastRefresh) >= age else { return }
        task?.cancel()
        task = Task {
            // Several screens ask at once.
            guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            await reschedule()
        }
    }

    /// Replaces what is pending with today's plan. If it can't be read, the old reminders stay.
    private func reschedule() async {
        await readStatus()
        guard let person, status != .notDetermined, status != .denied else { return }
        var items: [UpcomingExpense] = []
        do {
            for query in PaymentReminders.queries(role: person.role, storeId: person.storeId) {
                let answer: UpcomingResponse = try await APIClient.shared.request(endpoint: .upcomingExpenses, queryParams: query)
                items += answer.data
            }
        } catch { return }
        guard !Task.isCancelled, person == self.person else { return }
        lastRefresh = .now
        let plan = PaymentReminders.plan(items, snoozes: SnoozeStore.shared.snoozes, storeNames: person.storeNames, showsAmounts: showsAmounts, now: .now)
        center.removeAllPendingNotificationRequests()
        for reminder in plan { await add(reminder.id, reminder.title, reminder.body, at: reminder.fireDate) }
        guard person.role != .cashier else { return }
        for one in oneOffs where one.person == person.id { await add(one.id, "Por pagar", one.name, at: one.date) }
    }

    /// Scheduled without the network; the refresh then drops the bill's own reminder for the same time.
    func snoozed(_ occurrenceId: String, name: String, until date: Date) async -> Bool {
        guard await allow() else { return false }
        await add(PaymentReminders.snoozeId(occurrenceId), "Por pagar", name, at: date)
        refresh()
        return true
    }

    func remind(id: String, name: String, at date: Date) async {
        guard let person, await allow() else { return }
        oneOffs.append(OneOff(person: person.id, id: "gasto.\(id)", name: name, date: date))
        await add("gasto.\(id)", "Por pagar", name, at: date)
    }

    /// The phone was deactivated.
    func eraseAll() {
        person = nil
        clear()
        for key in [personKey, oneOffsKey, "avisos.montos"] { defaults.removeObject(forKey: key) }
    }

    private func clear() {
        task?.cancel()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    private var oneOffs: [OneOff] {
        get { (defaults.data(forKey: oneOffsKey).flatMap { try? JSONDecoder().decode([OneOff].self, from: $0) } ?? []).filter { $0.date > .now } }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: oneOffsKey) }
    }

    private func add(_ id: String, _ title: String, _ body: String, at date: Date) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        // An instant, not calendar parts: 9:00 is on the store's clock whatever the phone's time zone is.
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    // MARK: UNUserNotificationCenterDelegate

    // Completion handlers, answered on the main thread: the async versions answer from another one, and UIKit
    // crashes when the tap opens a closed app.

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async {
            self.opensExpenses = true
            completionHandler()
        }
    }
}
