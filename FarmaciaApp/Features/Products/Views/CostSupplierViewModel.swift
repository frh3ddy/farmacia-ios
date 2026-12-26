import Foundation
import FarmaciaKit

// MARK: - Cost & Supplier ViewModel

@MainActor
class CostSupplierViewModel: ObservableObject {
    @Published var suppliers: [ProductSupplier] = []
    @Published var costHistory: [SupplierCostHistoryGroup] = []
    // Starts true: ProductDetailView always calls loadData() unconditionally
    // on appear, so the very first render should already show the loading
    // skeleton rather than briefly flashing the "no data yet" empty state
    // before .task fires — that flash-then-flip was the reflow on navigate-in.
    @Published var isLoading = true
    /// Something didn't load: an empty list isn't "no suppliers".
    @Published private(set) var hasFailed = false
    /// The history answered at least once: until then nobody knows what was last paid.
    @Published private(set) var hasHistory = false
    
    /// Marks and quotes saved: a list asked for before one of them is already old.
    private var edits = 0

    private let apiClient = APIClient.shared
    
    func loadData(productId: String) async {
        isLoading = true
        defer { isLoading = false }
        
        // Guard against task cancellation to preserve existing data
        guard !Task.isCancelled else { return }
        
        hasFailed = false
        // Load both in parallel
        async let suppliersResult: () = loadSuppliers(productId: productId)
        async let costHistoryResult: () = loadCostHistory(productId: productId)
        _ = await (suppliersResult, costHistoryResult)
    }
    
    func apply(_ action: SupplierPrices.Action, supplierId: String, productId: String) async throws {
        struct Mark: Encodable { let supplierId: String }
        let response: ProductSuppliersResponse = action == .unmark
            ? try await apiClient.request(endpoint: .clearPreferredSupplier(productId: productId))
            : try await apiClient.request(endpoint: .preferredSupplier(productId: productId), body: Mark(supplierId: supplierId))
        suppliers = response.suppliers
        edits += 1
    }

    func quote(supplierId: String, cost: Double, productId: String) async throws {
        struct Quote: Encodable { let supplierId: String, cost: Double }
        let response: ProductSuppliersResponse = try await apiClient.request(endpoint: .quoteSupplier(productId: productId),
                                                                             body: Quote(supplierId: supplierId, cost: cost))
        suppliers = response.suppliers
        edits += 1
    }

    private func loadSuppliers(productId: String) async {
        let before = edits
        do {
            let response: ProductSuppliersResponse = try await apiClient.request(
                endpoint: .productSuppliers(productId: productId)
            )
            if before == edits { suppliers = response.suppliers }
        } catch {
            // What was loaded stays, also when the request was cancelled (pull-to-refresh ended).
            if !NetworkError.isCancellation(error) { hasFailed = true }
        }
    }
    
    private func loadCostHistory(productId: String) async {
        do {
            let response: ProductCostHistoryResponse = try await apiClient.request(
                endpoint: .productCostHistory(productId: productId)
            )
            costHistory = response.suppliers
            hasHistory = true
        } catch {
            // What was loaded stays, also when the request was cancelled (pull-to-refresh ended).
            if !NetworkError.isCancellation(error) { hasFailed = true }
        }
    }
}
