import Foundation
import FarmaciaKit

// MARK: - Expiring Products ViewModel (loads expiring product IDs from aging service)

@MainActor
class ExpiringProductsViewModel: ObservableObject {
    /// Products with a lot expiring within 90 days (or already expired); unavailable if the load failed.
    @Published var expiring: RiskSet = .loading
    /// Each product's expiring lots, for the row lines (Vencidos / Por vencer).
    @Published var lots: [String: [RowLot]] = [:]
    
    private let apiClient = APIClient.shared

    /// Back to loading, e.g. for another store.
    func reset() {
        expiring = .loading
        lots = [:]
    }
    
    /// Load products with batches expiring within 90 days (or already expired)
    func loadExpiringProducts(locationId: String) async {
        do {
            let response: ExpiringProductsResponse = try await apiClient.request(
                endpoint: .agingExpiring,
                queryParams: [
                    "locationId": locationId,
                    "withinDays": "90",
                    "includeExpired": "true"
                ]
            )
            
            expiring = .loaded(Set(response.products.map { $0.productId }))
            lots = Dictionary(uniqueKeysWithValues: response.products.map { product in
                (product.productId, product.batches.map {
                    RowLot(quantity: $0.quantity, unitCost: $0.unitCost, daysUntilExpiry: $0.daysUntilExpiry, isExpired: $0.isExpired)
                })
            })
        } catch {
            // Not "nothing expiring": the Por Vencer chip shows it couldn't load.
            expiring = expiring.after(failure: error)
        }
    }
}
