import Foundation
import Observation
import FarmaciaKit

// MARK: - Nuevo gasto view model (S22)
//
// The sheet's network and save flow. Every word, number and request body comes
// from FarmaciaKit (`ExpenseDraft`, `PayrollEntry`, `RepeatPlan`, ...). One draft
// per opening, so a retry replays the same `clientRequestId`s.

@MainActor
@Observable
final class GastoNuevoViewModel {
    var draft: ExpenseDraft
    /// "Recordarme" for an owed one-off (D4). Default 1 día antes.
    var remindOwed: Int? = 1

    // Payroll
    private(set) var people: [TeamMemberRecord] = []
    private(set) var weeks: [ClosedRange<StoreDay>]
    var selectedPersonId: String?
    private(set) var entry: PayrollEntry?
    private(set) var payrollLoading = false
    private(set) var payrollError: String?

    // Save
    private(set) var isSaving = false
    private(set) var saveError: String?

    let storeId: String
    let storeName: String
    private let client = APIClient.shared
    private var upcoming: [UpcomingExpense] = []
    private var config = PayrollConfigInput(fixed: [:])
    private var lastTask: Task<Void, Never>?
    private var payrollTask: Task<Void, Never>?
    private var createdRule: RecurringRule?
    private var peopleLoading = false

    init(role: StaffRole, storeId: String, storeName: String, today: StoreDay = .today()) {
        self.storeId = storeId
        self.storeName = storeName
        draft = ExpenseDraft(role: role, storeName: storeName, today: today)
        weeks = PayrollWeeks.closed(today: today)
        draft.payrollWeek = weeks.first
    }

    var isOwnerOrAccountant: Bool { draft.role == .owner || draft.role == .accountant }
    var isPayroll: Bool { draft.type == .payroll }

    // MARK: Type

    func pick(_ type: ExpenseCategory) {
        let wasPayroll = draft.type == .payroll
        draft.type = type
        if type == .payroll {
            draft.isGeneral = false
            draft.repeats = false
            // Payroll is booked as paid; the paid/owed choice is hidden for it.
            draft.isPaid = true
            Task { await loadPeople() }
        } else {
            if wasPayroll, entry != nil {
                // Don't carry a person's pay into another type.
                draft.amountText = ""
                draft.what = ""
                draft.vendor = ""
            }
            payrollTask?.cancel()
            payrollLoading = false
            entry = nil
            selectedPersonId = nil
            loadLast()
        }
    }

    func setGeneral(_ general: Bool) {
        draft.isGeneral = general
        loadLast()
    }

    // MARK: La última vez (D7)

    private func loadLast() {
        lastTask?.cancel()
        guard let type = draft.type, type != .payroll, !draft.isOffline else { return }
        let general = draft.isEffectivelyGeneral
        let store = storeId
        lastTask = Task { [weak self] in
            guard let self else { return }
            let found = try? await self.client.lastExpense(type: type, locationId: general ? nil : store, general: general)
            guard !Task.isCancelled, self.draft.type == type, self.draft.isEffectivelyGeneral == general else { return }
            self.draft.applyLast(found.map { LastExpenseInput(amount: $0.amount, vendor: $0.vendor, description: $0.description) })
        }
    }

    // MARK: Payroll

    func loadPeople() async {
        guard people.isEmpty, !draft.isOffline, !peopleLoading else { return }
        peopleLoading = true
        defer { peopleLoading = false }
        payrollError = nil
        do {
            async let members = client.teamMembers()
            async let due: UpcomingResponse = client.request(endpoint: .upcomingExpenses,
                                                             queryParams: ExpenseQuery.upcoming(locationId: storeId))
            let all = try await members
            people = all.filter { $0.works(at: storeId) }.sorted { $0.givenName < $1.givenName }
            upcoming = (try? await due.data) ?? []
            if isOwnerOrAccountant {
                // Fixed salaries: shown whole at the home store. A manager can't read payroll-config; the server
                // books a fixed salary at its home store (or refuses another store) either way (ask 25).
                let rows: PayrollConfigEnvelope? = try? await client.request(endpoint: .payrollConfig)
                let names = Dictionary(AuthManager.shared.availableLocations.map { ($0.id, $0.name) }) { first, _ in first }
                config = PayrollConfigInput(rows: rows?.data.map {
                    .init(teamMemberId: $0.teamMemberId, mode: $0.mode, homeLocationId: $0.homeLocationId, fixedAmount: $0.fixedAmount)
                } ?? [], storeNames: names)
            }
        } catch {
            payrollError = Self.message(error, fallback: "No pudimos cargar al equipo.")
        }
    }

    func selectPerson(_ id: String) {
        selectedPersonId = id
        refreshPayroll()
    }

    func selectWeek(_ week: ClosedRange<StoreDay>) {
        draft.payrollWeek = week
        refreshPayroll()
    }

    private func refreshPayroll() {
        payrollTask?.cancel()
        guard let id = selectedPersonId, let week = draft.payrollWeek,
              let person = people.first(where: { $0.id == id }) else { return }
        entry = nil
        payrollLoading = true
        payrollError = nil
        let store = storeId
        payrollTask = Task { [weak self] in
            guard let self else { return }
            do {
                let summary = try await self.client.payrollSummary(teamMemberId: id, week: week)
                guard !Task.isCancelled, self.selectedPersonId == id, self.draft.payrollWeek == week else { return }
                let made = PayrollEntry.make(summary: summary.input(name: person.fullName), upcoming: self.upcoming,
                                             config: self.config, week: week, locationId: store, role: self.draft.role)
                self.entry = made
                self.draft.amountText = AmountText.string(from: NSDecimalNumber(decimal: made.total).doubleValue)
                self.draft.what = made.fillText
                self.draft.vendor = person.fullName
            } catch {
                guard !Task.isCancelled else { return }
                self.payrollError = Self.message(error, fallback: "No pudimos leer los turnos de Square.")
            }
            self.payrollLoading = false
        }
    }

    var payrollNote: String? {
        if draft.isOffline { return "Sin conexión no se pueden leer los turnos de Square. Guarda la nómina cuando vuelva la señal." }
        guard let entry, let week = draft.payrollWeek else { return nil }
        switch entry.route {
        case .occurrence:
            return "Esta semana está en Por pagar (Nómina \(week.lowerBound.rangeText(to: week.upperBound))): al guardar se marca pagada ahí."
        case .payrollEndpoint: return nil
        }
    }

    // MARK: Save

    var canSave: Bool {
        guard draft.canSave, !isSaving else { return false }
        if isPayroll {
            guard !draft.isOffline, entry != nil else { return false }
        }
        return true
    }

    var summary: String {
        guard isPayroll, let entry, draft.canSave else {
            return isPayroll && draft.isOffline ? "La nómina se guarda con señal" : draft.summary
        }
        let base = draft.summary
        guard let stores = entry.storesText(total: draft.amount),
              let cut = base.range(of: " · \(storeName)", options: .backwards) else { return base }
        return base.replacingCharacters(in: cut, with: " · " + stores)
    }

    /// Returns the toast text on success.
    func save() async -> String? {
        guard canSave, let type = draft.type, let amount = draft.amount else { return nil }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        let note = draft.reference.trimmingCharacters(in: .whitespacesAndNewlines)
        let reference = note.isEmpty ? nil : note
        let toast = GastoNuevoToast.text(type: type, amount: amount, general: draft.isEffectivelyGeneral,
                                         storeName: storeName, queued: false)
        do {
            if isPayroll, let entry {
                let booked: [ExpenseRecord]
                switch entry.route {
                case .occurrence(let id):
                    let body = entry.payRequest(date: draft.date, reference: reference, total: amount, clientRequestId: draft.clientRequestId)
                    let paid: PayResponse = try await client.request(endpoint: .payUpcomingExpense(id: id), body: body)
                    booked = paid.data.expenses
                case .payrollEndpoint:
                    guard let body = entry.payrollRequest(date: draft.date, reference: reference, total: amount,
                                                          clientRequestId: draft.clientRequestId) else { return nil }
                    booked = try await client.createPayrollExpense(body)
                }
                // Name where the server booked it (ops 35b334e, deployed in c099483: a fixed salary goes to its home store).
                let names = Dictionary(AuthManager.shared.availableLocations.map { ($0.id, $0.name) }) { first, _ in first }
                    .merging([storeId: storeName]) { known, _ in known }
                return GastoNuevoToast.payroll(booked: booked, storeNames: names) ?? toast
            }
            if let plan = draft.repeatPlan, let ruleBody = draft.ruleRequest {
                return try await saveRepeating(plan: plan, ruleBody: ruleBody, toast: toast)
            }
            guard let body = draft.expenseRequest else { return nil }
            do {
                _ = try await client.createExpense(body)
            } catch NetworkError.queuedForSync {
                await scheduleOwedReminder(type: type)
                return GastoNuevoToast.text(type: type, amount: amount, general: false, storeName: storeName, queued: true)
            }
            await scheduleOwedReminder(type: type)
            return toast
        } catch {
            // No 409 here means saved: identical retries come back 200 (GastoNuevoSave).
            saveError = (error as? NetworkError).flatMap { GastoNuevoSave.message(for: $0, payroll: isPayroll) }
                ?? Self.message(error, fallback: "No pudimos guardar el gasto.")
            return nil
        }
    }

    /// D6: the rule first, then its occurrence or a plain expense. If the second call fails,
    /// the rule stays and the bill can be paid from Por pagar.
    private func saveRepeating(plan: RepeatPlan, ruleBody: CreateRecurringRuleRequest, toast: String) async throws -> String? {
        // POST /expenses/recurring has no clientRequestId: keep the rule so a retry only redoes the payment.
        let rule: RecurringRule
        if let made = createdRule { rule = made } else {
            rule = try await client.createRecurringRule(ruleBody)
            createdRule = rule
        }
        var current: RepeatPlan.Step = .createRule
        do {
            for step in plan.steps {
                current = step
                switch step {
                case .createRule: continue
                case .payOccurrence:
                    guard let id = plan.occurrenceId(ruleId: rule.id), let body = draft.payOccurrenceRequest else { continue }
                    let _: PayResponse = try await client.request(endpoint: .payUpcomingExpense(id: id), body: body)
                case .createExpense:
                    if let body = draft.expenseRequest { _ = try await client.createExpense(body) }
                }
            }
        } catch NetworkError.queuedForSync {
            // The plain-expense step is replay-safe (POST /expenses): it will be sent, so don't send them to Por pagar.
            return GastoNuevoToast.queuedAfterRule
        } catch {
            // A 409 isn't a replay on either step; a reused request id did save (with the old data): no wrapper.
            if let saved = (error as? NetworkError).flatMap({ GastoNuevoSave.repeating($0, step: current) }) {
                saveError = saved
                return nil
            }
            saveError = "Se agregó a Recurrentes, pero el pago no se registró: "
                + Self.message(error, fallback: "intenta de nuevo.") + " Págalo desde Gastos › Por pagar."
            return nil
        }
        return toast
    }

    /// D4: one local notification for an owed one-off, the chosen day before at 9:00.
    private func scheduleOwedReminder(type: ExpenseCategory) async {
        guard !draft.isPaid, let fire = ReminderOption.fireDate(due: draft.dueDate, daysBefore: remindOwed),
              fire > .now else { return }
        let name = draft.what.trimmingCharacters(in: .whitespaces).isEmpty
            ? (ExpenseDraft.chips.first { $0.type == type }?.label ?? type.title) : draft.what
        await SnoozeStore.shared.remind(id: "gasto.\(draft.clientRequestId)", name: name, at: fire)
    }

    private static func message(_ error: Error, fallback: String) -> String {
        if let network = error as? NetworkError, let text = network.errorDescription, !text.isEmpty { return text }
        return fallback
    }
}

// GET /expenses/payroll-config: only fixed salaries (home store, amount) are read here.
struct PayrollConfigEnvelope: Decodable {
    struct Row: Decodable { let teamMemberId: String; let mode: String; let homeLocationId: String?; let fixedAmount: String? }
    let data: [Row]
}
