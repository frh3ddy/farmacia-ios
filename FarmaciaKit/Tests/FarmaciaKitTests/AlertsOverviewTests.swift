import Foundation
import Testing
@testable import FarmaciaKit

/// Alertas' root (board Alertas): what each row says, and never "Todo en orden" on a failed load.
struct AlertsOverviewTests {
    private func counts(out: Int? = 0, low: Int = 0, margin: Int? = 0, paused: Int? = 0) -> ProductCountsResponse {
        ProductCountsResponse(total: 100, outOfStock: 50, lowStock: low, outAlert: out, lowMargin: margin, paused: paused, synced: 0, local: 0)
    }
    private let noExpiry = ExpiryAlerts(products: [])

    @Test("given alerts of every kind, should list Faltan, Vencidos and Margen bajo with their counts")
    func rows() {
        let expiry = ExpiryAlerts(expired: [.init(productId: "a", name: "A", units: 3, lots: 1, cash: 123, day: .now, days: -2)], soon: [])
        let rows = AlertsOverview.rows(counts: .loaded(counts(out: 3, low: 1, margin: 2)), expiry: .loaded(expiry), canViewCosts: true)
        #expect(rows.map(\.list) == [.missing, .expiry, .lowMargin])
        #expect(rows.map(\.figure) == ["4", "1", "2"])
        #expect(rows.map(\.tone) == [.critical, .critical, .caution])
        #expect(rows[0].detail == "3 sin stock · 1 con poco")
    }

    @Test("given only one kind of missing product, should not mention the other")
    func missingDetail() {
        let rows = AlertsOverview.rows(counts: .loaded(counts(low: 2)), expiry: .loaded(noExpiry), canViewCosts: true)
        #expect(rows.map(\.detail) == ["2 con poco"])
    }

    @Test("given a cashier, should never show Margen bajo, even if the server sends it")
    func cashier() {
        let rows = AlertsOverview.rows(counts: .loaded(counts(out: 1, margin: 5)), expiry: .loaded(noExpiry), canViewCosts: false)
        #expect(rows.map(\.list) == [.missing])
        #expect(AlertsOverview.rows(counts: .failed, expiry: .loaded(noExpiry), canViewCosts: false).map(\.list) == [.missing])
    }

    @Test("given a failed load, should keep its row and say so, not hide it")
    func failed() {
        let rows = AlertsOverview.rows(counts: .loaded(counts()), expiry: .failed, canViewCosts: true)
        #expect(rows.map(\.list) == [.expiry])
        #expect(rows[0].figure == nil)
        #expect(rows[0].detail == "No se pudo cargar. Desliza hacia abajo para reintentar.")
        #expect(rows[0].tone == .neutral)
        #expect(!rows[0].opens)
    }

    @Test("given a section still loading, should show no row for it yet")
    func loading() {
        #expect(AlertsOverview.rows(counts: .loading, expiry: .loading, canViewCosts: true).isEmpty)
    }

    @Test("Todo en orden needs every section loaded and empty; a cashier doesn't wait for Dinero detenido")
    func allClear() {
        let ok = AlertLoad.loaded(counts(paused: 700)), exp = AlertLoad.loaded(noExpiry), none = AlertLoad.loaded(StalledMoney(signals: [], total: 0))
        #expect(AlertsOverview.isAllClear(counts: ok, expiry: exp, stalled: none, canViewCosts: true))
        #expect(!AlertsOverview.isAllClear(counts: .failed, expiry: exp, stalled: none, canViewCosts: true))
        #expect(!AlertsOverview.isAllClear(counts: ok, expiry: .loading, stalled: none, canViewCosts: true))
        #expect(!AlertsOverview.isAllClear(counts: ok, expiry: exp, stalled: .failed, canViewCosts: true))
        #expect(AlertsOverview.isAllClear(counts: ok, expiry: exp, stalled: .failed, canViewCosts: false))
        #expect(!AlertsOverview.isAllClear(counts: .loaded(counts(out: 1)), expiry: exp, stalled: none, canViewCosts: true))
    }

    @Test("a cancelled reload keeps what's shown; a real failure replaces it")
    func afterFailure() {
        let shown = AlertLoad.loaded(1)
        #expect(shown.after(failure: CancellationError()) == .loaded(1))
        #expect(shown.after(failure: URLError(.notConnectedToInternet)) == .failed)
    }

    @Test("the Pausados list asks for the paused filter and keeps only paused rows")
    func pausedList() {
        #expect(ProductListQuery(locationId: "l", alert: .paused).params(page: 1, limit: 50)["filter"] == "paused")
        #expect(AlertList.paused.keeps(StockAlert(level: .none, paused: true)))
        #expect(!AlertList.paused.keeps(StockAlert(level: .out)))
        #expect(AlertList.paused.count(counts(paused: 721)) == 721)
    }

    @Test("given someone who orders, should show Por pedir instead of Faltan, also when it fails")
    func ordering() {
        let rows = AlertsOverview.rows(counts: .loaded(counts(out: 3, low: 1)), expiry: .loaded(noExpiry), canViewCosts: true, ordersStock: true)
        #expect(rows.map(\.list) == [.order])
        #expect(rows.first?.list.title == "Por pedir")
        #expect(rows.first?.figure == "4")
        #expect(AlertsOverview.rows(counts: .failed, expiry: .loaded(noExpiry), canViewCosts: false, ordersStock: true).map(\.list) == [.order])
    }
}
