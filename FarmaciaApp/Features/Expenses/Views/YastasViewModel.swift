import Foundation
import Observation
import FarmaciaKit

/// Yastás of the session store. Rules and words come from FarmaciaKit's `Yastas.swift`. Nothing queues offline.
@MainActor
@Observable
final class YastasViewModel {
    enum Balance {
        case loading
        case loaded(YastasWallet)
        /// No opening balance yet.
        case missing
        case failed
    }

    enum List<Item> {
        case loading
        case loaded([Item])
        case failed
    }

    private(set) var balance: Balance = .loading
    private(set) var days: List<YastasOperations.Day> = .loading
    private(set) var commissions: List<YastasCommission> = .loading
    private(set) var toast: String?
    private(set) var access = YastasAccess(role: .cashier, storeCount: 1)
    private(set) var storeId = ""
    private(set) var otherStores: [YastasTransferDraft.Store] = []
    private var me: SessionEmployee?

    private let client = APIClient.shared
    private var toastTask: Task<Void, Never>?

    func configure(employee: SessionEmployee?, role: StaffRole?, store: SessionLocation?, locations: [SessionLocation]) {
        if storeId != store?.id {
            balance = .loading
            days = .loading
            commissions = .loading
        }
        me = employee
        storeId = store?.id ?? ""
        otherStores = locations.filter { $0.id != storeId }.map { .init(id: $0.id, name: $0.name) }
        access = YastasAccess(role: role ?? .cashier, storeCount: locations.count)
    }

    func reload() async {
        async let wallet: Void = loadBalance()
        async let operations: Void = loadOperations()
        async let reports: Void = loadCommissions()
        _ = await (wallet, operations, reports)
    }

    private func loadBalance() async {
        let store = storeId
        do {
            let answer: Envelope<YastasWallet> = try await client.request(endpoint: .yastasWallet(locationId: store))
            guard store == storeId else { return }
            balance = .loaded(answer.data)
        } catch {
            guard store == storeId, !Task.isCancelled else { return }
            balance = YastasError.isMissingWallet(error) ? .missing : .failed
        }
    }

    private func loadOperations() async {
        let store = storeId
        do {
            // Only the owner and the manager may list the team; the others see their own name.
            async let staff: EmployeeListResponse? = access.seesTeam ? try? client.request(endpoint: .listEmployees) : nil
            async let booked = movements(store)
            let answer: Envelope<[YastasOperation]> = try await client.request(endpoint: .yastasOperations, queryParams: ["locationId": store])
            var names = Dictionary((await staff)?.data.map { ($0.id, $0.name) } ?? [], uniquingKeysWith: { first, _ in first })
            if let me { names[me.id] = me.name }
            let movements = try await booked
            guard store == storeId else { return }
            let stores = Dictionary(otherStores.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
            days = .loaded(YastasOperations.days(answer.data, movements: movements, names: names, stores: stores))
        } catch {
            guard store == storeId, !Task.isCancelled else { return }
            days = .failed
        }
    }

    /// Empty on a 404: a store without a balance yet.
    private func movements(_ store: String) async throws -> [YastasMovement] {
        do {
            let answer: Envelope<[YastasMovement]> = try await client.request(endpoint: .yastasMovements(locationId: store))
            return answer.data
        } catch where YastasError.isMissingWallet(error) {
            return []
        }
    }

    private func loadCommissions() async {
        guard access.seesCommissions else { return }
        let store = storeId
        do {
            let answer: Envelope<[YastasCommission]> = try await client.request(endpoint: .yastasCommissions, queryParams: ["locationId": store])
            guard store == storeId else { return }
            commissions = .loaded(answer.data)
        } catch {
            guard store == storeId, !Task.isCancelled else { return }
            commissions = .failed
        }
    }

    // MARK: Changes: nil when saved, else what to show

    func save(_ request: some Encodable, to endpoint: APIEndpoint, toast: String, notFound: String? = nil, conflict: String? = nil) async -> String? {
        do {
            try await client.requestVoid(endpoint: endpoint, body: request)
        } catch {
            await reload()
            return YastasError.text(error, notFound: notFound, conflict: conflict)
        }
        show(toast)
        await reload()
        return nil
    }

    func confirm(_ commission: YastasCommission) async {
        if let error = await save(YastasConfirmation(), to: .confirmYastasCommission(id: commission.id), toast: "Comisión confirmada.") {
            show(error)
        }
    }

    private func show(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func dismissToast() { toast = nil }

    private struct Envelope<T: Decodable>: Decodable { let data: T }
}
