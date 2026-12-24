import Foundation
import FarmaciaKit

/// Sugerencias para pausar: one page at a time. Pausing or dismissing shifts the pages, so the
/// current one loads again afterwards instead of the next one skipping products.
@MainActor
final class PauseSuggestionsViewModel: ObservableObject {
    @Published private(set) var page: AlertLoad<PauseSuggestionPage> = .loading
    @Published private(set) var isWorking = false
    @Published var picked: Set<String> = []
    @Published var toast: String?
    @Published var errorMessage: String?

    var selection: [PauseSuggestion] { page.value?.selectable.filter { picked.contains($0.id) } ?? [] }

    /// Only the last request may set the page: a slow one can't replace a newer one.
    private var request = 0

    func load(page number: Int? = nil, locationId: String) async {
        let number = number ?? page.value?.page ?? 1
        request += 1
        let current = request
        do {
            var answer = try await fetch(number, locationId: locationId)
            while let previous = answer.pageToReload { answer = try await fetch(previous, locationId: locationId) }
            guard current == request else { return }
            page = .loaded(answer)
            picked.formIntersection(page.value?.selectable.map(\.id) ?? [])
        } catch {
            guard current == request else { return }
            if page.value == nil { page = page.after(failure: error) } else { show(error) }
        }
    }

    private func fetch(_ number: Int, locationId: String) async throws -> PauseSuggestionPage {
        try await APIClient.shared.request(endpoint: .pauseSuggestions, queryParams: ["locationId": locationId, "page": "\(number)", "limit": "50"])
    }

    func pause(_ items: [PauseSuggestion], reason: PauseReason, locationId: String) async {
        await act(locationId: locationId, done: items.count == 1 ? "Pausado: deja de alertar aquí" : "\(items.count) pausados: dejan de alertar aquí") {
            try await APIClient.shared.requestVoid(endpoint: .pauseProducts, body: BulkPauseRequest(locationId: locationId, items: items, reason: reason))
        }
    }

    func dismiss(_ items: [PauseSuggestion], locationId: String) async {
        await act(locationId: locationId, done: items.count == 1 ? "Sugerencia descartada" : "\(items.count) sugerencias descartadas") {
            try await APIClient.shared.requestVoid(endpoint: .dismissPauseSuggestions, body: DismissSuggestionsRequest(locationId: locationId, items: items))
        }
    }

    /// The two products the pause form needs for an equivalent.
    func products(for item: PauseSuggestion, locationId: String) async -> (Product, Product?)? {
        isWorking = true
        defer { isWorking = false }
        func product(_ id: String) async throws -> Product {
            let answer: ProductDetailResponse = try await APIClient.shared.request(endpoint: .getProduct(id: id), queryParams: ["locationId": locationId])
            return answer.data
        }
        do {
            let paused = try await product(item.product.id)
            guard let equivalent = item.equivalent else { return (paused, nil) }
            return (paused, try await product(equivalent.id))
        } catch {
            show(error)
            return nil
        }
    }

    private func act(locationId: String, done: String, _ send: () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await send()
            picked = []
            toast = done
        } catch {
            show(error)
            return
        }
        await load(locationId: locationId)
    }

    private func show(_ error: Error) {
        if NetworkError.isCancellation(error) { return }
        errorMessage = (error as? NetworkError)?.errorDescription ?? "Revisa la conexión e intenta de nuevo."
    }
}
