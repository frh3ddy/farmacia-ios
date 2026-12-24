import Foundation
import Observation
import FarmaciaKit

// MARK: - Nómina view model (S24)
//
// Network calls and state only: every word, number and request body comes from
// FarmaciaKit (`NominaTeam`, `NominaPeriod`, `NominaSummary`, `ShiftEdit`,
// `NominaError`, `NominaCache`). Shift edits are never queued offline (D10):
// PUT/DELETE /labor/shifts carry no request id and aren't on OfflineReplay's list.

/// This PIN session's loads, memory only (D10). A new session (employee, store or PIN login) empties it.
@MainActor
enum NominaSessionCache {
    static var cache = NominaCache(session: "")
}

@MainActor
@Observable
final class NominaViewModel {
    enum TeamState: Equatable {
        case loading
        case loaded
        /// Offline and nothing loaded this session ("sin equipo").
        case offlineNoTeam
        case failed(String)
    }

    enum SummaryState {
        case idle
        case loading
        case loaded(PayrollSummaryRecord, savedAt: Date, stale: Bool)
        /// Offline and nothing saved for this person and period ("nada guardado").
        case offlineNothing(saved: ClosedRange<StoreDay>?)
        case failed(String)
    }

    private(set) var teamState: TeamState = .loading
    private(set) var summaryState: SummaryState = .idle
    private(set) var team: NominaTeam?
    /// The team came from the session cache because Square couldn't be reached.
    private(set) var teamStaleAt: Date?
    /// Offline: who is clocked in now isn't known.
    private(set) var liveUnknown = false
    private(set) var toast: String?

    var selectedId: String?
    var period: NominaPeriod = .week(offset: 0)
    var wantsAll = false

    // The sheet (D7, D8).
    var edit: ShiftEdit?
    private(set) var isSaving = false
    private(set) var sheetError: String?
    var confirmDelete = false

    private(set) var role: StaffRole = .cashier
    private(set) var storeId = ""
    private(set) var storeName = "Sucursal"
    private(set) var storeNames: [String: String] = [:]
    private var members: [TeamMemberRecord] = []
    private var config: [PayrollConfigRow] = []
    private var active: [ActiveShiftRecord] = []
    private var activeFetchedAt = Date()

    private let client = APIClient.shared
    private var summaryTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    var isOwner: Bool { role == .owner }
    var scope: NominaScope { NominaScope.make(role: role, storeId: storeId, wantsAll: wantsAll) }
    var canPickScope: Bool { isOwner && storeNames.count > 1 }
    private var readsConfig: Bool { role == .owner || role == .accountant }
    /// The owner reads every store in one call and filters on the phone (D2); anyone else sends the session store.
    private var requestScope: String? { isOwner ? nil : storeId }

    var scopeLine: String {
        if scope == .all {
            return "Turnos marcados en Square · " + (storeNames.count == 2 ? "las dos sucursales" : "las \(storeNames.count) sucursales")
        }
        return "Turnos marcados en Square en \(storeName)" + (isOwner ? "" : " · tu sucursal")
    }

    var selectedChip: NominaTeam.Chip? { team?.chips.first { $0.id == selectedId } }

    func configure(role: StaffRole?, employeeId: String?, sessionStartedAt: Date?, store: SessionLocation?,
                   locations: [SessionLocation]) {
        self.role = role ?? .cashier
        storeId = store?.id ?? ""
        storeName = store?.name ?? "Sucursal"
        storeNames = Dictionary(locations.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        if let store, storeNames[store.id] == nil { storeNames[store.id] = store.name }
        let session = "\(employeeId ?? "")|\(storeId)|\(sessionStartedAt?.timeIntervalSince1970 ?? 0)"
        NominaSessionCache.cache.reset(session: session)
        // A store switch: the old store's summary must not land on the new one.
        summaryTask?.cancel()
    }

    /// "Revisar turnos" in Por pagar: open on that person and week once the team is in (Fredy 2026-12-02).
    private var pendingStart: (memberId: String?, week: ClosedRange<StoreDay>?)?

    func start(memberId: String?, week: ClosedRange<StoreDay>?) {
        guard memberId != nil || week != nil else { return }
        pendingStart = (memberId, week)
    }

    // MARK: Team and "En turno ahora" (D1, D9)

    func loadTeam() async {
        if team == nil { teamState = .loading }
        // The pull outlives the screen: after a lock or a store switch its answer isn't the new session's.
        let session = NominaSessionCache.cache.session
        do {
            async let membersCall = client.teamMembers()
            async let configCall = fetchConfig(readable: readsConfig)
            let (members, config) = try await (membersCall, configCall)
            guard session == NominaSessionCache.cache.session else { return }
            self.members = members
            self.config = config
            teamStaleAt = nil
            NominaSessionCache.cache.storeTeam(members: members, config: config, at: Date(), session: session)
        } catch {
            if Task.isCancelled || NominaError.isCancelled(error) || session != NominaSessionCache.cache.session { return }
            if let saved = NominaSessionCache.cache.team, NominaError.isOffline(error) {
                members = saved.members
                config = saved.config
                teamStaleAt = saved.savedAt
            } else if NominaError.isOffline(error) {
                teamState = .offlineNoTeam
                return
            } else {
                teamState = .failed(NominaError.text(error, action: .load))
                return
            }
        }
        await loadActive()
        if Task.isCancelled || session != NominaSessionCache.cache.session { return }
        teamState = .loaded
        rebuildTeam(reloadIfChanged: false)
        if let pending = pendingStart {
            pendingStart = nil
            let start = NominaStart.make(memberId: pending.memberId, week: pending.week,
                                         chips: team?.chips.map(\.id) ?? [], today: .today())
            selectedId = start.memberId
            period = start.period
        }
        loadSummary()
    }

    /// payroll-config is owner and accountant only (D5); a manager reads nobody's pay mode.
    private func fetchConfig(readable: Bool) async throws -> [PayrollConfigRow] {
        readable ? try await client.payrollConfig() : []
    }

    private func loadActive() async {
        do {
            // The owner gets every store and the scope filters on the phone, so switching scope needs no call.
            active = try await client.activeShifts(locationId: requestScope)
            activeFetchedAt = Date()
            liveUnknown = false
        } catch {
            if Task.isCancelled || NominaError.isCancelled(error) { return }
            active = []
            liveUnknown = true
        }
    }

    /// A scope switch can drop the selected person: pick the first chip and load them.
    func rebuildTeam(reloadIfChanged: Bool = true) {
        team = NominaTeam.make(members: members, active: active, scope: scope, storeNames: storeNames,
                               fetchedAt: activeFetchedAt)
        guard selectedChip == nil else { return }
        selectedId = team?.chips.first?.id
        if reloadIfChanged { loadSummary() }
    }

    func setScope(all: Bool) {
        wantsAll = all
        rebuildTeam()
    }

    func select(_ id: String, thisWeek: Bool = false) {
        selectedId = id
        if thisWeek { period = .week(offset: 0) }
        loadSummary()
    }

    func setPeriod(_ new: NominaPeriod) {
        period = new
        loadSummary()
    }

    // MARK: Summary

    /// One load at a time: a new chip, period or retry cancels the one in flight so a late answer can't win.
    func loadSummary() {
        summaryTask?.cancel()
        guard let member = selectedId else { summaryState = .idle; return }
        let bounds = period.bounds(today: .today())
        let scope = requestScope
        let session = NominaSessionCache.cache.session
        if let saved = NominaSessionCache.cache.summary(member: member, scope: scope, period: bounds) {
            summaryState = .loaded(saved.value, savedAt: saved.savedAt, stale: false)
        } else {
            summaryState = .loading
        }
        summaryTask = Task { [weak self] in
            guard let self else { return }
            do {
                let record = try await client.payrollSummary(teamMemberId: member, week: bounds, locationId: scope)
                guard !Task.isCancelled, session == NominaSessionCache.cache.session else { return }
                let now = Date()
                NominaSessionCache.cache.store(record, member: member, scope: scope, period: bounds, at: now, session: session)
                summaryState = .loaded(record, savedAt: now, stale: false)
            } catch {
                guard !Task.isCancelled, !NominaError.isCancelled(error),
                      session == NominaSessionCache.cache.session else { return }
                let saved = NominaSessionCache.cache.summary(member: member, scope: scope, period: bounds)
                if NominaError.isOffline(error) {
                    if let saved {
                        summaryState = .loaded(saved.value, savedAt: saved.savedAt, stale: true)
                    } else {
                        summaryState = .offlineNothing(saved: NominaSessionCache.cache.latestSaved(member: member, scope: scope))
                    }
                } else {
                    summaryState = .failed(NominaError.text(error, action: .load))
                }
            }
        }
    }

    func goToSaved(_ bounds: ClosedRange<StoreDay>) {
        setPeriod(NominaPeriod.containing(bounds, today: .today()))
    }

    func refresh() async {
        await loadTeam()
    }

    func summary(offline: Bool) -> NominaSummary? {
        guard case .loaded(let record, _, let stale) = summaryState, let chip = selectedChip else { return nil }
        return NominaSummary.make(.init(shifts: record.shifts, hourlyRate: record.hourlyRate, name: chip.short,
                                        config: config.first { $0.teamMemberId == chip.id }, role: role, scope: scope,
                                        sessionStoreId: storeId, storeNames: storeNames, period: period,
                                        today: .today(), offline: offline || stale))
    }

    // MARK: Sheet (D7, D8)

    func open(_ row: NominaSummary.Row, paysByHour: Bool) {
        guard row.canEdit, let chip = selectedChip else { return }
        sheetError = nil
        confirmDelete = false
        edit = ShiftEdit(shift: row.shift, personName: chip.fullName, storeName: row.storeName, paysByHour: paysByHour,
                         now: Date())
    }

    func closeSheet() {
        edit = nil
        sheetError = nil
        confirmDelete = false
    }

    func save() async {
        guard let edit, let body = edit.body, edit.canSave, !isSaving else { return }
        isSaving = true
        sheetError = nil
        defer { isSaving = false }
        do {
            _ = try await client.updateShift(id: edit.shift.id, body)
            finished(edit.savedToast)
        } catch {
            sheetError = NominaError.text(error, action: .save)
            if case .httpError(404, _)? = error as? NetworkError { refetchAfterChange() }
        }
    }

    func delete() async {
        guard let edit, !isSaving else { return }
        isSaving = true
        sheetError = nil
        defer { isSaving = false }
        do {
            try await client.deleteShift(id: edit.shift.id)
            finished(edit.deletedToast)
        } catch {
            sheetError = NominaError.text(error, action: .delete)
            if case .httpError(404, _)? = error as? NetworkError { refetchAfterChange() }
        }
    }

    /// Close, say so, and refetch the summary and who is clocked in (the server's rows are the sums, D4).
    private func finished(_ text: String) {
        closeSheet()
        show(text)
        refetchAfterChange()
    }

    private func refetchAfterChange() {
        loadSummary()
        Task {
            await loadActive()
            rebuildTeam()
        }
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
}
