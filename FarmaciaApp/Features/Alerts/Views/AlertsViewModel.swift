import Foundation
import FarmaciaKit

/// Alertas' root: independent loads, so one failing doesn't hide the others.
@MainActor
final class AlertsViewModel: ObservableObject {
    @Published private(set) var counts: AlertLoad<ProductCountsResponse> = .loading
    @Published private(set) var expiry: AlertLoad<ExpiryAlerts> = .loading
    @Published private(set) var stalled: AlertLoad<StalledMoney> = .loading
    /// Por pedir, for who orders.
    @Published private(set) var needs: AlertLoad<PurchaseNeeds> = .loading
    /// How many products could be paused; nil until it loads, or if it failed: the card is optional.
    @Published private(set) var suggestions: Int?
    private var locationId: String?

    func load(locationId: String, canViewCosts: Bool, isManager: Bool) async {
        if self.locationId != locationId {
            self.locationId = locationId
            counts = .loading
            expiry = .loading
            stalled = .loading
            suggestions = nil
            needs = .loading
        }
        async let counts: () = loadCounts(locationId)
        async let expiry: () = loadExpiry(locationId)
        async let stalled: () = canViewCosts ? loadStalled(locationId) : ()
        async let suggestions: () = isManager ? loadSuggestions(locationId) : ()
        async let needs: () = isManager ? loadNeeds(locationId) : ()
        _ = await (counts, expiry, stalled, suggestions, needs)
    }

    // An answer for the store just left is dropped.

    private func loadCounts(_ store: String) async {
        do {
            let answer: ProductCountsResponse = try await APIClient.shared.request(endpoint: .productCounts, queryParams: ["locationId": store])
            if store == locationId { counts = .loaded(answer) }
        } catch {
            if store == locationId { counts = counts.after(failure: error) }
        }
    }

    private func loadExpiry(_ store: String) async {
        do {
            let answer: ExpiringProductsResponse = try await APIClient.shared.request(
                endpoint: .agingExpiring,
                queryParams: ["locationId": store, "withinDays": "\(ExpiryAlerts.windowDays)", "includeExpired": "true"])
            if store == locationId { expiry = .loaded(ExpiryAlerts(products: answer.products)) }
        } catch {
            if store == locationId { expiry = expiry.after(failure: error) }
        }
    }

    private func loadNeeds(_ store: String) async {
        do {
            let answer: PurchaseNeedsResponse = try await APIClient.shared.request(endpoint: .purchaseNeeds, queryParams: ["locationId": store])
            if store == locationId { needs = .loaded(answer.data) }
        } catch {
            if store == locationId { needs = needs.after(failure: error) }
        }
    }

    private func loadSuggestions(_ store: String) async {
        let answer: PauseSuggestionPage? = try? await APIClient.shared.request(endpoint: .pauseSuggestions, queryParams: ["locationId": store, "limit": "1"])
        if store == locationId, let answer { suggestions = answer.totalCount }
    }

    /// Groups opened past their first rows come back as long as they were: this also runs on the way back from a product.
    private func loadStalled(_ store: String) async {
        do {
            var answer = try await stalledMoney(store)
            // Read again after each wait: rows asked for while this ran must not be lost.
            var reopened: [StalledMoney.Page] = []
            while store == locationId, let page = stalled.value?.openPages.first(where: { !reopened.contains($0) }) {
                reopened.append(page)
                answer.reopen(try await stalledMoney(store, group: page.group, limit: page.limit, offset: 0), page.group)
            }
            if store == locationId { stalled = .loaded(answer) }
        } catch {
            if store == locationId { stalled = stalled.after(failure: error) }
        }
    }

    /// The group's next rows. False if they couldn't load.
    func loadMoreStalled(_ group: StalledMoney.Group) async -> Bool {
        guard let store = locationId else { return true }
        do {
            let page = try await stalledMoney(store, group: group.id, limit: StalledMoney.pageSize, offset: group.nextOffset)
            // Reloaded meanwhile: this page belongs to the list before.
            guard store == locationId, var money = stalled.value, money.groups.first(where: { $0.id == group.id }) == group else { return true }
            money.append(page, to: group.id)
            stalled = .loaded(money)
            return true
        } catch {
            if case NetworkError.cancelled = error { return true }
            return false
        }
    }

    private func stalledMoney(_ store: String, group: StalledMoney.GroupCode? = nil, limit: Int = 0, offset: Int = 0) async throws -> StalledMoney {
        var params = ["locationId": store]
        if let group {
            params["group"] = group.rawValue
            params["limit"] = "\(limit)"
            params["offset"] = "\(offset)"
        }
        return try await APIClient.shared.request(endpoint: .agingStalled, queryParams: params)
    }
}
