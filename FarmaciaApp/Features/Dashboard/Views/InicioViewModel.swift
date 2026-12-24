import Foundation
import FarmaciaKit

/// Inicio's figures: independent loads, so one failing doesn't hide the others.
@MainActor
final class InicioViewModel: ObservableObject {
    /// Kept when a later load fails: the screen says how old it is.
    @Published private(set) var report: DashboardReport?
    @Published private(set) var loadedAt: Date?
    @Published private(set) var hasFailed = false
    @Published private(set) var lots: [ExpiringBatchInfo]?
    @Published private(set) var unpaid: UnpaidExpenses?
    /// Both stores, after general expenses.
    @Published private(set) var businessProfit: String?
    private var key: String?

    func load(locationId: String, canViewCosts: Bool, canViewProfit: Bool) async {
        let (start, end) = DashboardPeriod.thisMonth.days()
        // Another store or another month: the old figures aren't this one's.
        let key = "\(locationId)|\(start)"
        if self.key != key {
            self.key = key
            report = nil
            loadedAt = nil
            hasFailed = false
            lots = nil
            unpaid = nil
            businessProfit = nil
        }
        let range = ["startDate": start, "endDate": end]
        let store = range.merging(["locationId": locationId]) { $1 }
        async let report: () = loadReport(store, key)
        async let lots: () = canViewCosts ? loadLots(locationId, key) : ()
        async let unpaid: () = canViewProfit ? loadUnpaid(store, key) : ()
        async let business: () = canViewProfit ? loadBusiness(range, key) : ()
        _ = await (report, lots, unpaid, business)
    }

    // An answer for the store or month just left is dropped.

    private func loadReport(_ query: [String: String], _ key: String) async {
        do {
            let answer: DashboardReport = try await APIClient.shared.request(endpoint: .dashboardReport, queryParams: query)
            guard key == self.key else { return }
            report = answer
            loadedAt = Date()
            hasFailed = false
        } catch {
            if key == self.key, !NetworkError.isCancellation(error) { hasFailed = true }
        }
    }

    private func loadLots(_ locationId: String, _ key: String) async {
        let answer: ExpiringProductsResponse? = try? await APIClient.shared.request(
            endpoint: .agingExpiring, queryParams: ["locationId": locationId, "withinDays": "90", "includeExpired": "true"])
        if key == self.key, let answer { lots = answer.products.flatMap(\.batches) }
    }

    private func loadUnpaid(_ query: [String: String], _ key: String) async {
        let answer: ReportResponse<UnpaidExpenses>? = try? await APIClient.shared.request(endpoint: .pendingExpenses, queryParams: query)
        if key == self.key, let answer { unpaid = answer.data }
    }

    private func loadBusiness(_ query: [String: String], _ key: String) async {
        let answer: ReportResponse<ProfitLossReport>? = try? await APIClient.shared.request(endpoint: .profitLossReport, queryParams: query)
        if key == self.key, let answer { businessProfit = answer.data.netProfit.amount }
    }
}
