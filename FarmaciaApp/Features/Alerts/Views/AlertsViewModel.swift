import Foundation
import FarmaciaKit

/// Alertas' root: three independent loads, so one failing doesn't hide the others.
@MainActor
final class AlertsViewModel: ObservableObject {
    @Published private(set) var counts: AlertLoad<ProductCountsResponse> = .loading
    @Published private(set) var expiry: AlertLoad<ExpiryAlerts> = .loading
    @Published private(set) var stalled: AlertLoad<StalledMoney> = .loading
    private var locationId: String?

    func load(locationId: String, canViewCosts: Bool) async {
        if self.locationId != locationId {
            self.locationId = locationId
            counts = .loading
            expiry = .loading
            stalled = .loading
        }
        async let counts: () = loadCounts(locationId)
        async let expiry: () = loadExpiry(locationId)
        async let stalled: () = canViewCosts ? loadStalled(locationId) : ()
        _ = await (counts, expiry, stalled)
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
                queryParams: ["locationId": store, "withinDays": "\(Expiry.warningDays)", "includeExpired": "true"])
            if store == locationId { expiry = .loaded(ExpiryAlerts(products: answer.products)) }
        } catch {
            if store == locationId { expiry = expiry.after(failure: error) }
        }
    }

    private func loadStalled(_ store: String) async {
        do {
            // 200 is the server's maximum.
            let answer: StalledMoney = try await APIClient.shared.request(endpoint: .agingSignals, queryParams: ["locationId": store, "limit": "200"])
            if store == locationId { stalled = .loaded(answer) }
        } catch {
            if store == locationId { stalled = stalled.after(failure: error) }
        }
    }
}
