import Foundation
import Observation
import FarmaciaKit

// MARK: - Gastos view model (S21)
//
// Fetches Por pagar (store, plus general for owner and accountant) and one month
// of expenses, then hands the raw data to FarmaciaKit (`DueList`, `ExpenseMonth`,
// `PayDraft`, `PayToast`) which decides every word and number on screen. This
// class only does the network, the loading states and the pay flow.

@MainActor
@Observable
final class GastosViewModel {
    enum Load<Value> {
        case loading
        case loaded(Value)
        case failed(String)
    }

    /// Everything loaded for the store shown, in one value: a store change replaces it whole, so one store's bills
    /// can't end up in the other's totals.
    private struct StoreData {
        var due: Load<DueList> = .loading
        var monthLoad: Load<ExpenseMonth> = .loading
        var upcoming: [UpcomingExpense] = []
        var payrollUnavailable = false
        var rules: [RecurringRule] = []
        var expenses: [ExpenseRecord] = []
        var generalExpenses: [ExpenseRecord] = []
    }

    private var data = StoreData()

    // MARK: Who and where

    private(set) var storeId = ""
    private(set) var storeName = "Sucursal"
    /// Another store than the app's is only looked at: nothing here pays, edits or snoozes.
    private(set) var isReadOnly = false
    private(set) var canSeeGeneral = false
    private var role: StaffRole?
    private(set) var canJoinOtherStores = false
    private(set) var locationNames: [String: String] = [:]

    // MARK: Por pagar

    var due: Load<DueList> { data.due }

    // MARK: Month

    private(set) var month = MonthYear(date: .now, timeZone: TimeZone(identifier: "America/Mexico_City")!)
    var monthLoad: Load<ExpenseMonth> { data.monthLoad }

    // MARK: Pay sheet

    var draft: PayDraft?
    private(set) var isPaying = false
    private(set) var payError: String?

    // MARK: Toast

    private(set) var toast: String?

    private let client = APIClient.shared
    private let snoozes: SnoozeStore
    private var dueTask: Task<Void, Never>?
    private var monthTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init(snoozes: SnoozeStore? = nil) {
        self.snoozes = snoozes ?? .shared
    }

    // MARK: - Session

    /// Reads which store is shown and the person's role there. Another store starts empty: never one store's
    /// numbers under the other's name.
    func configure(_ peek: StorePeek, locations: [SessionLocation]) {
        let store = peek.shown
        let role = store?.role
        if store?.id != storeId {
            data = StoreData()
        }
        isReadOnly = peek.isReadOnly
        storeId = store?.id ?? ""
        storeName = store?.name ?? "Sucursal"
        // D6: the encargado never sees general rows. Contador gets the owner's view.
        canSeeGeneral = peek.homeRole == .owner || peek.homeRole == .accountant
        self.role = role
        canJoinOtherStores = locations.count > 1
        locationNames = Dictionary(locations.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - Loading

    func reload() async {
        async let a: Void = loadDue()
        async let b: Void = loadMonth()
        _ = await (a, b)
    }

    func loadDue() async {
        dueTask?.cancel()
        let store = storeId
        let general = canSeeGeneral
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.fetchDue(store: store, general: general)
                guard !Task.isCancelled, store == self.storeId else { return }
                self.data.upcoming = result.upcoming
                self.data.payrollUnavailable = result.unavailable
                self.data.rules = result.rules
                self.data.due = .loaded(self.makeDueList(rules: result.rules))
                PaymentReminderCenter.shared.refresh()
                // "Falta pagar del mes" reads the same upcoming list. The month request can finish first,
                // or before a payment is reflected, so rebuild it whenever Por pagar lands.
                if case .loaded = self.data.monthLoad { self.data.monthLoad = .loaded(self.makeMonth()) }
            } catch {
                guard !Task.isCancelled, store == self.storeId else { return }
                self.data.due = .failed(Self.message(error, fallback: "No pudimos cargar lo que hay por pagar."))
                // Its bills left the screen, so the month can't count them either.
                if case .loaded = self.data.monthLoad { self.data.monthLoad = .loaded(self.makeMonth()) }
            }
        }
        dueTask = task
        await task.value
    }

    func loadMonth() async {
        monthTask?.cancel()
        let store = storeId
        let wanted = month
        let general = canSeeGeneral
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.fetchMonth(wanted, store: store, general: general)
                // A newer month or another store was asked for while this was in flight.
                guard !Task.isCancelled, store == self.storeId, wanted == self.month else { return }
                self.data.expenses = result.store
                self.data.generalExpenses = result.general
                self.data.monthLoad = .loaded(self.makeMonth())
            } catch {
                guard !Task.isCancelled, store == self.storeId, wanted == self.month else { return }
                self.data.monthLoad = .failed(Self.message(error, fallback: "No pudimos cargar los gastos del mes."))
            }
        }
        monthTask = task
        await task.value
    }

    func goToMonth(_ target: MonthYear) async {
        month = target
        data.monthLoad = .loading
        await loadMonth()
    }

    // MARK: Fetch

    private func fetchDue(store: String, general: Bool) async throws -> (upcoming: [UpcomingExpense], unavailable: Bool, rules: [RecurringRule]) {
        async let own: UpcomingResponse = client.request(endpoint: .upcomingExpenses, queryParams: ExpenseQuery.upcoming(locationId: store, days: ExpenseQuery.farthestDays))
        async let ownRules: RecurringRulesEnvelope = client.request(endpoint: .recurringExpenses, queryParams: ExpenseQuery.rules(locationId: store))
        var all = try await own
        var rules = try await ownRules.data
        var items = all.data
        var unavailable = all.payrollUnavailable
        if general {
            // D8: the business's own bills, listed after the store's.
            async let more: UpcomingResponse = client.request(endpoint: .upcomingExpenses, queryParams: ExpenseQuery.upcoming(locationId: nil, general: true, days: ExpenseQuery.farthestDays))
            async let moreRules: RecurringRulesEnvelope = client.request(endpoint: .recurringExpenses, queryParams: ExpenseQuery.rules(locationId: nil, general: true))
            all = try await more
            items += all.data
            rules += try await moreRules.data
            unavailable = unavailable || all.payrollUnavailable
        }
        return (items, unavailable, rules)
    }

    private func fetchMonth(_ month: MonthYear, store: String, general: Bool) async throws -> (store: [ExpenseRecord], general: [ExpenseRecord]) {
        async let own: ExpenseListEnvelope = client.request(endpoint: .listExpenses, queryParams: ExpenseQuery.month(month, locationId: store))
        guard general else { return (try await own.data, []) }
        async let shared: ExpenseListEnvelope = client.request(endpoint: .listExpenses, queryParams: ExpenseQuery.month(month, locationId: nil, general: true))
        return (try await own.data, try await shared.data)
    }

    // MARK: Build

    private var today: StoreDay { StoreDay.today() }

    private func makeDueList(rules: [RecurringRule]) -> DueList {
        let soon = data.upcoming.dueSoon(today: today)
        let store = soon.filter { $0.locationId != nil }
        let general = soon.filter { $0.locationId == nil }
        return DueList.make(store: store, general: general, rules: rules, payrollUnavailable: data.payrollUnavailable,
                            snoozes: snoozes.snoozes, storeName: storeName, today: today, now: .now)
    }

    private var bills: ExpenseMonth.Bills {
        switch data.due {
        case .loading: .loading
        case .failed: .failed
        case .loaded: .known
        }
    }

    private func makeMonth() -> ExpenseMonth {
        ExpenseMonth.make(expenses: data.expenses, general: data.generalExpenses, upcoming: data.upcoming, payrollUnavailable: data.payrollUnavailable, bills: bills,
                          month: month, today: today, storeName: storeName, canSeeGeneral: canSeeGeneral)
    }

    // MARK: - Snooze

    func snooze(_ rowId: String) async {
        guard !isReadOnly, case .loaded(let list) = due, let row = list.rows.first(where: { $0.id == rowId }) else { return }
        let scheduled = await snoozes.snooze(rowId, name: row.name)
        data.due = .loaded(makeDueList(rules: data.rules))
        show(scheduled ? Snoozes.toast(for: row.name) : "Lo ocultamos hasta mañana a las 9:00 a.m. Activa las notificaciones para que te avisemos.")
    }

    // MARK: - Editar gasto

    func editDraft(_ row: ExpenseMonth.Row) -> ExpenseEditDraft? {
        guard !isReadOnly, let role, let record = (data.expenses + data.generalExpenses).first(where: { $0.id == row.id }) else { return nil }
        return ExpenseEditDraft(record, role: role, today: today)
    }

    // MARK: - Payroll payments

    /// Square's names by team member id.
    private(set) var teamNames: Load<[String: String]> = .loading
    private var names: [String: String] { if case .loaded(let names) = teamNames { names } else { [:] } }

    func loadTeamNames() async {
        if case .loaded = teamNames { return }
        teamNames = .loading
        do {
            let members = try await client.teamMembers()
            teamNames = .loaded(Dictionary(members.map { ($0.id, $0.fullName) }, uniquingKeysWith: { first, _ in first }))
        } catch {
            teamNames = .failed("No pudimos traer los nombres de Square.")
        }
    }

    /// The row as it is now; nil once its last payment is gone.
    func payrollRow(id: String) -> ExpenseMonth.Row? {
        let loaded: ExpenseMonth? = if case .loaded(let month) = monthLoad { month } else { nil }
        // A failed load leaves `expenses` as they were.
        return ExpenseMonth.payrollRow(id: id, loaded: loaded, lastSeen: makeMonth())
    }

    func payments(_ row: ExpenseMonth.Row) -> [PayrollPayment] {
        PayrollPayment.list(data.expenses.filter { row.payrollIds.contains($0.id) }, names: names)
    }

    var canEditPayroll: Bool { role.map(ExpenseEditDraft.canEditPayroll) ?? false }

    func editDraft(paymentId: String) -> ExpenseEditDraft? {
        guard !isReadOnly, let role, let record = data.expenses.first(where: { $0.id == paymentId }) else { return nil }
        return ExpenseEditDraft(record, role: role, today: today, person: PayrollPayment.name(of: record, in: names))
    }

    /// Nil when saved, else what to show.
    func save(_ draft: ExpenseEditDraft) async -> String? {
        await change("Guardamos los cambios de \(draft.name).") {
            try await client.requestVoid(endpoint: .updateExpense(id: draft.id), body: draft.request)
        }
    }

    /// Nil when deleted, else what to show.
    func delete(_ draft: ExpenseEditDraft) async -> String? {
        await change("Eliminamos \(draft.name).") {
            try await client.requestVoid(endpoint: .deleteExpense(id: draft.id))
            // Gone even if the reload fails.
            data.expenses.removeAll { $0.id == draft.id }
        }
    }

    func markPayrollPaid(_ row: ExpenseMonth.Row) async {
        let error = await change("\(row.name): pagada.") {
            for id in row.owedPayrollIds {
                try await client.requestVoid(endpoint: .updateExpense(id: id), body: ExpenseEditDraft.Request.paid)
            }
        }
        if let error { show(error) }
    }

    private func change(_ done: String, _ request: () async throws -> Void) async -> String? {
        do {
            try await request()
        } catch {
            // It may have been saved and only the answer lost, or some of several.
            await reload()
            return Self.message(error, fallback: "No se pudo guardar. Intenta de nuevo.")
        }
        show(done)
        await reload()
        return nil
    }

    // MARK: - Pay

    func openPay(_ rowId: String) {
        guard !isReadOnly, case .loaded(let list) = due, let occurrence = list.occurrence(id: rowId) else { return }
        payError = nil
        draft = PayDraft(occurrence, rule: list.rule(for: rowId), storeName: storeName, today: today, canJoinOtherStores: canJoinOtherStores)
    }

    func closePay() {
        draft = nil
        payError = nil
    }

    /// Books the payment. Returns true when the sheet can close.
    /// Each request carries a `clientRequestId` made when the sheet opened, so a retry after a
    /// timeout or a half-finished payroll replays instead of booking twice.
    func pay() async -> Bool {
        guard let draft, draft.canPay, !isPaying, case .loaded = due else { return false }
        let occurrenceId = draft.occurrenceId
        let name = draft.occurrenceName
        isPaying = true
        payError = nil
        defer { isPaying = false }

        var booked: [ExpenseRecord] = []
        for request in draft.requests {
            do {
                let response: PayResponse = try await client.request(endpoint: .payUpcomingExpense(id: occurrenceId), body: request)
                booked += response.data.expenses
            } catch {
                // No 409 here means paid: an identical retry comes back 200 with what it booked (PayError).
                payError = PayError.text(error, bookedSome: !booked.isEmpty)
                await reload()
                return false
            }
        }

        if draft.settlesOccurrence { PaymentReminderCenter.shared.paid(occurrenceId) }
        self.draft = nil
        show(PayToast.text(name: name, booked: booked, storeId: storeId, locationNames: locationNames))
        await reload()
        return true
    }

    // MARK: - Toast

    func show(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func dismissToast() {
        toastTask?.cancel()
        toast = nil
    }

    // MARK: - Errors

    /// The API's own Spanish message when it sent one, else `fallback`.
    private static func message(_ error: Error, fallback: String) -> String {
        if let network = error as? NetworkError, let text = network.errorDescription, !text.isEmpty { return text }
        return fallback
    }
}
