import Foundation
import FarmaciaKit

// MARK: - Products Aging ViewModel

/// How many products "Sin venta en 90 días" has: the server's count, by the same rule as Alertas' Dinero detenido.
@MainActor
class ProductsAgingViewModel: ObservableObject {
    @Published private(set) var stalledCount: AlertLoad<Int> = .loading

    /// Back to loading, e.g. for another store.
    func reset() { stalledCount = .loading }

    func loadStalledCount(locationId: String) async {
        do {
            let money: StalledMoney = try await APIClient.shared.request(endpoint: .agingStalled, queryParams: ["locationId": locationId])
            stalledCount = .loaded(money.products)
        } catch {
            // Not 0: the filter shows it couldn't load.
            stalledCount = stalledCount.after(failure: error)
        }
    }
}
