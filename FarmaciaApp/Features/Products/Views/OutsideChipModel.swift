import Foundation
import FarmaciaKit

// MARK: - Outside Chip Model
//
// "N más fuera de Vencidos": with a search and a state on, how many matches the same search has without the state.
// One request for page 1 with limit 1, only for its total; a newer request replaces one in flight.

@MainActor
final class OutsideChipModel: ObservableObject {
    @Published private(set) var matchesWithoutChip: Int?
    private var generation = 0

    func load(_ query: ProductListQuery?) async {
        generation += 1
        let ticket = generation
        guard let query else { matchesWithoutChip = nil; return }
        do {
            let response: ProductListResponse = try await APIClient.shared.request(
                endpoint: .listProducts, queryParams: query.params(page: 1, limit: 1),
                extraQueryItems: query.extraQueryItems)
            guard ticket == generation else { return }
            matchesWithoutChip = response.totalCount ?? response.count
        } catch {
            guard ticket == generation else { return }
            matchesWithoutChip = nil
        }
    }
}
