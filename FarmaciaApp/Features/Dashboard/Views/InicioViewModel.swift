import Foundation
import FarmaciaKit

/// Inicio's figures: independent loads, so one failing doesn't hide the others.
@MainActor
final class InicioViewModel: ObservableObject {
    // Each is kept when a later load fails: `refresh` says how old it is.
    @Published private(set) var refresh = RefreshState()
    @Published private(set) var report: DashboardReport?
    @Published private(set) var lots: [ExpiringBatchInfo]?
    @Published private(set) var unpaid: UnpaidExpenses?
    /// Both stores, after general expenses.
    @Published private(set) var businessProfit: String?
    /// What the store still needs, for the owner; nil until it loads, or if it failed: the card is optional.
    @Published private(set) var setup: StoreSetup?
    private var key: String?

    func load(locationId: String, canViewCosts: Bool, canViewProfit: Bool, isOwner: Bool) async {
        let (start, end) = DashboardPeriod.thisMonth.days()
        // Another store or another month: the old figures aren't this one's.
        let key = "\(locationId)|\(start)"
        if self.key != key {
            self.key = key
            report = nil
            refresh = RefreshState()
            lots = nil
            unpaid = nil
            businessProfit = nil
            setup = nil
        }
        let range = ["startDate": start, "endDate": end]
        let store = range.merging(["locationId": locationId]) { $1 }
        async let report = fetch(DashboardReport.self, .dashboardReport, store, key) { self.report = $0 }
        async let lots = canViewCosts
            ? fetch(ExpiringProductsResponse.self, .agingExpiring, ["locationId": locationId, "withinDays": "90", "includeExpired": "true"], key) {
                self.lots = $0.products.flatMap(\.batches)
            } : true
        async let unpaid = canViewProfit
            ? fetch(ReportResponse<UnpaidExpenses>.self, .pendingExpenses, store, key) { self.unpaid = $0.data } : true
        async let business = canViewProfit
            ? fetch(ReportResponse<ProfitLossReport>.self, .profitLossReport, range, key) { self.businessProfit = $0.data.netProfit.amount } : true
        async let setup = isOwner
            ? fetch(ReportResponse<StoreSetup>.self, .storeSetup, ["locationId": locationId], key) { self.setup = $0.data } : true
        let results = await [report, lots, unpaid, business]
        _ = await setup
        if key == self.key { refresh.finish(results) }
    }

    /// Whether it loaded; nil: cancelled. An answer for the store or month just left is dropped.
    private func fetch<Answer: Decodable>(_: Answer.Type, _ endpoint: APIEndpoint, _ query: [String: String], _ key: String,
                                          apply: @MainActor (Answer) -> Void) async -> Bool? {
        do {
            let answer: Answer = try await APIClient.shared.request(endpoint: endpoint, queryParams: query)
            if key == self.key { apply(answer) }
            return true
        } catch {
            return NetworkError.isCancellation(error) ? nil : false
        }
    }
}
