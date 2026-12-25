import Foundation
import FarmaciaKit

/// Valuación: one report per store and, for the owner, one for the whole business (it adds what is in
/// transit). One failing doesn't hide the others.
@MainActor
final class StockValueViewModel: ObservableObject {
    @Published private(set) var stores: [String: StockValue] = [:]
    @Published private(set) var business: StockValue?
    @Published private(set) var refresh = RefreshState()

    func load(storeIds: [String], includesBusiness: Bool) async {
        let results = await withTaskGroup(of: Bool?.self) { group in
            for store in storeIds {
                group.addTask { await self.fetch(["locationId": store]) { self.stores[store] = $0 } }
            }
            if includesBusiness {
                group.addTask { await self.fetch([:]) { self.business = $0 } }
            }
            return await group.reduce(into: [Bool?]()) { $0.append($1) }
        }
        refresh.finish(results)
    }

    /// Whether it loaded; nil: cancelled.
    private func fetch(_ query: [String: String], apply: @MainActor (StockValue) -> Void) async -> Bool? {
        do {
            let answer: ReportResponse<ValuationReport> = try await APIClient.shared.request(
                endpoint: .valuationReport, queryParams: query)
            apply(StockValue(answer.data))
            return true
        } catch {
            return NetworkError.isCancellation(error) ? nil : false
        }
    }
}
