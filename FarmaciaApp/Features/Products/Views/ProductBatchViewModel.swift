import Foundation
import FarmaciaKit

// MARK: - Product Batch ViewModel (FIFO valuation)

@MainActor
class ProductBatchViewModel: ObservableObject {
    @Published var batches: [BatchValuation] = []
    @Published var isLoading = false
    
    /// The last load failed with no lots on screen: "Sin lotes" would be false.
    @Published private(set) var hasFailed = false
    
    private let apiClient = APIClient.shared
    
    func loadBatches(productId: String, locationId: String) async {
        isLoading = true
        defer { isLoading = false }
        
        // Guard against task cancellation to preserve existing data
        guard !Task.isCancelled else { return }
        
        await loadValuation(productId: productId, locationId: locationId)
    }
    
    private func loadValuation(productId: String, locationId: String) async {
        do {
            let response: ValuationReportResponse = try await apiClient.request(
                endpoint: .valuationReport,
                queryParams: [
                    "locationId": locationId,
                    "productId": productId
                ]
            )
            // Extract batches from the product valuation
            if let productValuation = response.data.byProduct.first {
                batches = productValuation.batches ?? []
            } else {
                batches = []
            }
            hasFailed = false
        } catch {
            // Cancelled (pull-to-refresh ended) or failed: what's on screen stays.
            if !NetworkError.isCancellation(error) { hasFailed = batches.isEmpty }
        }
    }
}
