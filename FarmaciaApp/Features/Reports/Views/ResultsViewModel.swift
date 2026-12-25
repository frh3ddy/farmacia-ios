import Foundation
import FarmaciaKit

/// Resultados: one report per store and one for the whole business, loaded together. One failing
/// doesn't hide the others.
@MainActor
final class ResultsViewModel: ObservableObject {
    @Published private(set) var stores: [String: ProfitLossReport] = [:]
    @Published private(set) var failedStores: Set<String> = []
    /// Every store and the general expenses.
    @Published private(set) var business: ProfitLossReport?
    /// The manager's figures: goods only. The server refuses them the profit report.
    @Published private(set) var goods: DashboardReport?
    @Published private(set) var refresh = RefreshState()
    /// The dates the figures cover.
    @Published private(set) var range: ResultsRange?
    private var key: String?

    func load(range: ResultsRange, storeIds: [String], isGoodsOnly: Bool) async {
        let (start, end) = range.days()
        let key = "\(start)|\(end)|\(storeIds.joined(separator: ","))|\(isGoodsOnly)"
        if self.key != key {
            self.key = key
            self.range = range
            stores = [:]
            failedStores = []
            business = nil
            goods = nil
            refresh = RefreshState()
        }
        let dates = ["startDate": start, "endDate": end]

        if isGoodsOnly {
            guard let store = storeIds.first else { return }
            let loaded = await fetch(DashboardReport.self, .dashboardReport, dates.merging(["locationId": store]) { $1 }, key) { self.goods = $0 }
            if key == self.key { refresh.finish([loaded]) }
            return
        }

        let results = await withTaskGroup(of: Bool?.self) { group in
            for store in storeIds {
                group.addTask {
                    let loaded = await self.fetch(ReportResponse<ProfitLossReport>.self, .profitLossReport,
                                                  dates.merging(["locationId": store]) { $1 }, key) { self.stores[store] = $0.data }
                    await self.mark(store, loaded: loaded, key: key)
                    return loaded
                }
            }
            group.addTask {
                await self.fetch(ReportResponse<ProfitLossReport>.self, .profitLossReport, dates, key) { self.business = $0.data }
            }
            return await group.reduce(into: [Bool?]()) { $0.append($1) }
        }
        if key == self.key { refresh.finish(results) }
    }

    private func mark(_ store: String, loaded: Bool?, key: String) {
        guard key == self.key, let loaded else { return }
        if loaded { failedStores.remove(store) } else { failedStores.insert(store) }
    }

    /// Whether it loaded; nil: cancelled. An answer for dates just left is dropped.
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
