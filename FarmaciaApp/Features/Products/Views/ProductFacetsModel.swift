import Foundation
import FarmaciaKit

// MARK: - Product Facets Model
//
// Loads GET /products/facets for the category grid on the start screen and for the Filtros sheet. One request per
// change of search / state / selection; a newer request replaces an older one still in flight.

@MainActor
final class ProductFacetsModel: ObservableObject {
    @Published private(set) var facets: ProductFacets?
    @Published private(set) var failed = false

    private var generation = 0

    func load(locationId: String?, search: String, filter: ProductFilter?, selection: FacetSelection) async {
        guard let locationId else { return }
        generation += 1
        let ticket = generation
        var params = ["locationId": locationId]
        let trimmed = search.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { params["search"] = trimmed }
        if let value = filter?.apiValue { params["filter"] = value }
        for item in selection.queryItems where item.name != "attr" { params[item.name] = item.value }
        let attrs = selection.queryItems.filter { $0.name == "attr" }
        do {
            let response: ProductFacetsResponse = try await APIClient.shared.request(endpoint: .productFacets, queryParams: params, extraQueryItems: attrs)
            guard ticket == generation else { return }
            facets = response.data
            failed = false
        } catch {
            guard ticket == generation, !NetworkError.isCancellation(error) else { return }
            failed = true
        }
    }

    func reset() {
        generation += 1
        facets = nil
        failed = false
    }
}
