import Foundation
import Observation
import FarmaciaKit

// MARK: - Recurrentes view models (S23)
//
// The list (GET /expenses/recurring + /upcoming?days=366, store and general) and
// the editor sheet's network and save flow. Every word, number and request body
// comes from FarmaciaKit (`RecurrentesList`, `RecurringDraft`, `PayrollStaff`).
// No offline queue: a rule edit replayed late could undo a newer one (D12).

@MainActor
@Observable
final class RecurrentesViewModel {
    enum Load {
        case loading
        case loaded(RecurrentesList)
        case failed(String)
    }

    private(set) var load: Load = .loading
    private(set) var toast: String?
    var editor: RecurrenteEditorModel?

    private(set) var storeId = ""
    private(set) var storeName = "Sucursal"
    private(set) var role: StaffRole = .cashier
    private var stores: [PayrollStaff.Store] = []

    private var rules: [RecurringRule] = []
    private var generalRules: [RecurringRule] = []
    private var upcoming: [UpcomingExpense] = []

    private let client = APIClient.shared
    private var toastTask: Task<Void, Never>?

    var canEdit: Bool { role == .owner || role == .accountant }

    func configure(role: StaffRole?, store: SessionLocation?, locations: [SessionLocation]) {
        self.role = role ?? .cashier
        storeId = store?.id ?? ""
        storeName = store?.name ?? "Sucursal"
        stores = locations.map { PayrollStaff.Store(id: $0.id, name: $0.name) }
    }

    // MARK: Loading

    func reload() async {
        let store = storeId
        do {
            async let own = client.recurringRules(locationId: store)
            async let due = client.upcoming(locationId: store, days: 366)
            var rules = try await own
            var items = try await due.data
            var general: [RecurringRule] = []
            var crew: String?
            if canEdit {
                // D6: the business's own rules, owner and accountant.
                async let shared = client.recurringRules(locationId: nil, general: true)
                async let sharedDue = client.upcoming(locationId: nil, general: true, days: 366)
                general = try await shared
                items += try await sharedDue.data
                if rules.contains(where: { $0.kind == .payroll }) { crew = await crewText() }
            }
            guard store == storeId else { return }
            rules.sort { $0.name < $1.name }
            self.rules = rules
            self.generalRules = general
            self.upcoming = items
            PaymentReminderCenter.shared.refresh()
            load = .loaded(RecurrentesList.make(rules: rules, general: general, upcoming: items, role: role,
                                                today: .today(), crew: crew))
        } catch {
            guard store == storeId, !(error is CancellationError) else { return }
            if case .loaded = load { show(Self.message(error, fallback: "No pudimos actualizar los recurrentes.")); return }
            load = .failed(Self.message(error, fallback: "No pudimos cargar los gastos recurrentes."))
        }
    }

    /// "5 personas (4 por horas, 1 sueldo fijo)"; nil when the team or config can't be read.
    private func crewText() async -> String? {
        async let members = client.teamMembers()
        async let config = client.payrollConfig()
        guard let members = try? await members, let config = try? await config else { return nil }
        return PayrollStaff.make(members: members, config: config, summaries: [], storeId: storeId, stores: stores,
                                 freq: .weekly).crewText
    }

    // MARK: Editor

    private var storeHasPayroll: Bool { rules.contains { $0.kind == .payroll } }

    func startNew(_ template: RecurringDraft.Template? = nil) {
        let draft = template.map {
            RecurringDraft(template: $0, storeId: storeId, storeName: storeName, today: .today(), storeHasPayroll: storeHasPayroll)
        } ?? RecurringDraft(storeId: storeId, storeName: storeName, today: .today(), storeHasPayroll: storeHasPayroll)
        editor = RecurrenteEditorModel(draft: draft, stores: stores)
    }

    func edit(_ id: String) {
        guard canEdit, let rule = (rules + generalRules).first(where: { $0.id == id }) else { return }
        let today = StoreDay.today()
        let draft = RecurringDraft(rule: rule, estimate: RecurrentesList.estimate(rule, upcoming),
                                   overdue: RecurrentesList.overdue(rule, upcoming: upcoming, today: today),
                                   storeId: storeId, storeName: storeName, today: today, storeHasPayroll: storeHasPayroll)
        editor = RecurrenteEditorModel(draft: draft, stores: stores)
    }

    /// The sheet saved, paused or deleted: close it, say so and refetch.
    func finished(_ text: String) {
        editor = nil
        show(text)
        Task { await reload() }
    }

    // MARK: Toast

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

    /// The API's own Spanish message when it sent one, else `fallback`.
    static func message(_ error: Error, fallback: String) -> String {
        if let network = error as? NetworkError, let text = network.errorDescription, !text.isEmpty { return text }
        return fallback
    }
}

// MARK: - Editor sheet

@MainActor
@Observable
final class RecurrenteEditorModel: Identifiable {
    let id = UUID()
    var draft: RecurringDraft
    var staff: PayrollStaff?
    private(set) var staffError: String?
    private(set) var isSaving = false
    private(set) var error: String?
    private let stores: [PayrollStaff.Store]
    private let client = APIClient.shared

    init(draft: RecurringDraft, stores: [PayrollStaff.Store]) {
        self.draft = draft
        self.stores = stores
    }

    var canSave: Bool { draft.canSave && !isSaving && (!draft.isPayroll || staff?.canSave ?? true) }

    // MARK: Payroll people (D7)

    /// The team, its config and last closed week (one payroll-summary per person, in parallel).
    func loadStaff() async {
        guard draft.isPayroll, staff == nil else { return }
        staffError = nil
        let store = draft.storeId
        let week = PayrollWeeks.closed(today: draft.today, count: 1)[0]
        do {
            async let members = client.teamMembers()
            async let config = client.payrollConfig()
            let team = try await members
            let rows = try await config
            let ids = team.filter { $0.works(at: store) }.map(\.id)
            let summaries = await withTaskGroup(of: PayrollSummaryRecord?.self) { group in
                for id in ids {
                    group.addTask { try? await APIClient.shared.payrollSummary(teamMemberId: id, week: week) }
                }
                var found: [PayrollSummaryRecord] = []
                for await summary in group { if let summary { found.append(summary) } }
                return found
            }
            // The sheet closed, or Nómina was left, while the team loaded.
            guard !Task.isCancelled, draft.isPayroll else { return }
            staff = PayrollStaff.make(members: team, config: rows, summaries: summaries, storeId: store, stores: stores,
                                      freq: draft.schedule.freq)
        } catch {
            guard !Task.isCancelled else { return }
            staffError = RecurrentesViewModel.message(error, fallback: "No pudimos cargar al equipo.")
        }
    }

    // MARK: Save

    /// Returns the toast on success. Payroll: the people first, then the rule (D7).
    func save() async -> String? {
        guard canSave else { return nil }
        isSaving = true
        error = nil
        defer { isSaving = false }
        var peopleSaved = false
        do {
            if draft.isNew {
                // No clientRequestId on this POST: keep the rules as they were before the first try, so a retry
                // (or the check after a timeout) can tell whether that try already made the rule.
                let baseline: [RecurringRule]
                let now: [RecurringRule]
                if let kept = createBaseline, kept.general == draft.isGeneral {
                    baseline = kept.rules
                    now = try await scopeRules()
                } else {
                    baseline = try await scopeRules()
                    now = baseline
                    createBaseline = (draft.isGeneral, baseline)
                }
                if draft.savedMatch(before: baseline, after: now) != nil { return draft.saveToast }
                if let conflict = draft.payrollConflict(in: now) {
                    error = conflict
                    return nil
                }
            }
            if draft.isPayroll, var staff, !staff.changes.isEmpty {
                try await client.setPayrollConfig(staff.changes)
                staff.markSaved()
                self.staff = staff
                peopleSaved = true
            }
            if let rule = draft.original {
                let body = draft.updateBody
                if !body.isEmpty { _ = try await client.updateRecurringRule(id: rule.id, body) }
            } else {
                do {
                    _ = try await client.createRecurringRule(draft.createBody)
                } catch {
                    // A lost answer may have been saved: look before letting them try again.
                    switch error {
                    case NetworkError.timeout, NetworkError.networkUnavailable:
                        if let baseline = createBaseline?.rules, let now = try? await scopeRules(),
                           draft.savedMatch(before: baseline, after: now) != nil { return draft.saveToast }
                    default: break
                    }
                    throw error
                }
            }
            return draft.saveToast
        } catch {
            let text = RecurrentesViewModel.message(error, fallback: "No pudimos guardar el recurrente.")
            self.error = peopleSaved ? "Los cambios de las personas ya se guardaron, pero la nómina no: " + text : text
            return nil
        }
    }

    /// The rules where the new one would land (the store's, or the general ones).
    private var createBaseline: (general: Bool, rules: [RecurringRule])?

    private func scopeRules() async throws -> [RecurringRule] {
        try await client.recurringRules(locationId: draft.isGeneral ? nil : draft.storeId, general: draft.isGeneral)
    }

    /// D4: Pausar recurrente / Reanudar.
    func togglePause() async -> String? {
        guard let rule = draft.original, !isSaving else { return nil }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            _ = try await client.updateRecurringRule(id: rule.id, draft.pauseBody)
            return draft.pauseToast
        } catch {
            self.error = RecurrentesViewModel.message(error, fallback: "No pudimos cambiar la pausa.")
            return nil
        }
    }

    /// D11: after the confirmation dialog.
    func delete() async -> String? {
        guard let rule = draft.original, !isSaving else { return nil }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            try await client.deleteRecurringRule(id: rule.id)
            return RecurringDraft.deleteToast
        } catch {
            self.error = RecurrentesViewModel.message(error, fallback: "No pudimos eliminar el recurrente.")
            return nil
        }
    }
}
