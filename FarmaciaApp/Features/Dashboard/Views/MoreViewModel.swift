import Foundation
import Observation
import FarmaciaKit

/// Más' badges, one load each. One that fails just isn't shown: the screen it's on says why.
@MainActor
@Observable
final class MoreViewModel {
    private(set) var bills: MoreMenu.Badge?
    private(set) var onShift: MoreMenu.Badge?
    private(set) var missingPIN: MoreMenu.Badge?
    private var storeId: String?
    private let gastos = GastosViewModel()

    /// The accountant gets no badges (the board): they work across stores.
    func load(role: StaffRole?, store: SessionLocation?, locations: [SessionLocation]) async {
        guard let store, let role, role == .owner || role == .manager else { return clear() }
        if storeId != store.id { clear() }
        storeId = store.id
        let here = StorePeek.Store(id: store.id, name: store.name, role: role)
        gastos.configure(StorePeek(current: here, available: [], selection: nil, allowed: []), locations: locations)

        // Each badge shows as soon as its own answer comes: Square's can take seconds.
        async let due: Void = loadBills(store.id)
        async let shifts: Void = loadShifts(store.id)
        async let staff: Void = loadStaff(store.id, isOwner: role == .owner)
        _ = await (due, shifts, staff)
    }

    private func loadBills(_ store: String) async {
        await gastos.loadDue()
        guard !Task.isCancelled, storeId == store else { return }
        if case .loaded(let list) = gastos.due {
            bills = MoreMenu.bills(due: list.rows.map(\.dueDate), today: .today())
        } else {
            bills = nil
        }
    }

    private func loadShifts(_ store: String) async {
        let active = try? await APIClient.shared.activeShifts(locationId: store)
        guard !Task.isCancelled, storeId == store else { return }
        onShift = MoreMenu.onShift(active?.count ?? 0)
    }

    private func loadStaff(_ store: String, isOwner: Bool) async {
        guard isOwner else { return }
        let staff: EmployeeListResponse? = try? await APIClient.shared.request(endpoint: .listEmployees)
        guard !Task.isCancelled, storeId == store else { return }
        missingPIN = MoreMenu.missingPIN(staff?.data.filter { $0.isActive && !$0.hasPIN }.count ?? 0)
    }

    private func clear() {
        storeId = nil
        bills = nil
        onShift = nil
        missingPIN = nil
    }
}
