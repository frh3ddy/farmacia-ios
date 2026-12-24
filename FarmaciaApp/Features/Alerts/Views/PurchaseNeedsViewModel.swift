import Foundation
import FarmaciaKit

/// Por pedir: the needs and the products behind them.
@MainActor
final class PurchaseNeedsViewModel: ObservableObject {
    @Published private(set) var needs: AlertLoad<PurchaseNeeds> = .loading
    @Published private(set) var products: [String: Product] = [:]
    @Published var errorMessage: String?

    var entries: [PurchaseEntry] {
        (needs.value?.rows ?? []).map { row in
            let product = products[row.productId]
            return PurchaseEntry(row: row, stock: product?.totalInventory, rate: product?.stockAlert?.rate,
                                 codes: [product?.gtin, product?.sku, product?.displayName, product?.generatedName].compactMap { $0 } + (product?.barcodes ?? []).map(\.code),
                                 isOutHere: product?.stockAlert?.level == .out)
        }
    }

    func load(locationId: String) async {
        // The needs only name the product; its photo, price and stock come from the ranked lists.
        async let out = rows(of: .out, locationId: locationId)
        async let low = rows(of: .low, locationId: locationId)
        do {
            let answer: PurchaseNeedsResponse = try await APIClient.shared.request(endpoint: .purchaseNeeds, queryParams: ["locationId": locationId])
            let fresh = await out + low
            // Bought for another store, or a list that failed: the saved catalog.
            let saved = ProductCacheManager.shared.products(ids: answer.data.rows.map(\.productId))
            products = Dictionary((saved + fresh).map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            needs = .loaded(answer.data)
        } catch {
            // What's on screen stays; with nothing on screen, the screen says it failed.
            if needs.value == nil { needs = needs.after(failure: error) } else if !NetworkError.isCancellation(error) { errorMessage = AlertsOverview.failureText }
        }
    }

    func update(_ product: Product) { products[product.id] = product }

    private func rows(of list: AlertList, locationId: String) async -> [Product] {
        let query = ProductListQuery(locationId: locationId, alert: list)
        var all: [Product] = []
        var page = 1
        while let answer: ProductListResponse = try? await APIClient.shared.request(endpoint: .listProducts, queryParams: query.params(page: page, limit: 200)) {
            all += answer.data
            guard answer.hasMore == true else { break }
            page += 1
        }
        return all
    }
}
