import Foundation
import Testing
@testable import FarmaciaKit

/// Alertas' root (board Alertas): what each row says, and never "Todo en orden" on a failed load.
struct AlertsOverviewTests {
    private func counts(out: Int? = 0, low: Int = 0, margin: Int? = 0, paused: Int? = 0) -> ProductCountsResponse {
        ProductCountsResponse(total: 100, outOfStock: 50, lowStock: low, outAlert: out, lowMargin: margin, paused: paused, synced: 0, local: 0)
    }
    private let noExpiry = ExpiryAlerts(products: [])
    private let noStalled = try! JSONDecoder().decode(StalledMoney.self, from: Data(#"{"total":{"products":0,"cash":"0"},"groups":[]}"#.utf8))

    @Test("given alerts of every kind, should list Faltan, Vencidos and Margen bajo with their counts")
    func rows() {
        let old = Date(timeIntervalSince1970: 1_700_000_000)
        let lot = ExpiringBatchInfo(batchId: "l", quantity: 3, unitCost: 41, cashValue: 123, expiryDate: old, daysUntilExpiry: 0, isExpired: true,
                                    batchNumber: nil, supplierName: nil, receivedAt: old)
        let expiry = ExpiryAlerts(products: [ExpiringProduct(productId: "a", productName: "A", sku: nil, totalUnits: 3, totalCashAtRisk: nil, batchCount: 1,
                                                             expiredCount: 1, soonestExpiryDate: old, soonestDaysUntilExpiry: 0, severity: "HIGH", batches: [lot])])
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
        let ok = AlertLoad.loaded(counts(paused: 700)), exp = AlertLoad.loaded(noExpiry), none = AlertLoad.loaded(noStalled)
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

    private func needs(_ rows: String) throws -> AlertLoad<PurchaseNeeds> {
        .loaded(try JSONDecoder().decode(PurchaseNeeds.self, from: Data(#"{"receivingLocationId":null,"suppliesLocationIds":["lol"],"rows":[\#(rows)]}"#.utf8)))
    }
    private let forOther = #"{"product":{"id":"p1","name":"A"},"level":"out","priority":1,"needHere":0,"forOthers":[{"locationId":"lol","need":2,"fromSpare":0,"toOrder":2}],"toOrderTotal":2}"#
    private let onItsWay = #"{"product":{"id":"p2","name":"B"},"level":"low","priority":1,"needHere":0,"forOthers":[],"toOrderTotal":0}"#

    @Test("given only another store's needs, should still show Por pedir and not Todo en orden")
    func orderingForOthers() throws {
        let needs = try needs(forOther + "," + onItsWay)
        let rows = AlertsOverview.rows(counts: .loaded(counts()), expiry: .loaded(noExpiry), needs: needs, canViewCosts: true)
        #expect(rows.map(\.list) == [.order])
        #expect(rows.first?.figure == "1")
        #expect(rows.first?.detail == "1 sin stock")
        #expect(!AlertsOverview.isAllClear(counts: .loaded(counts()), expiry: .loaded(noExpiry), stalled: .loaded(noStalled), needs: needs, canViewCosts: true))
    }

    @Test("given everything is already on its way, should keep the row, not in red")
    func onTheWay() throws {
        let row = AlertsOverview.rows(counts: .loaded(counts(low: 1)), expiry: .loaded(noExpiry), needs: try needs(onItsWay), canViewCosts: false).first
        #expect(row?.figure == "0")
        #expect(row?.tone == .neutral)
    }

    @Test("given the needs failed or are loading, should say so or wait, and never be all clear")
    func needsNotLoaded() throws {
        #expect(AlertsOverview.rows(counts: .loaded(counts(out: 2)), expiry: .loaded(noExpiry), needs: .failed, canViewCosts: false).map(\.figure) == [nil])
        #expect(AlertsOverview.rows(counts: .loaded(counts(out: 2)), expiry: .loaded(noExpiry), needs: .loading, canViewCosts: false).isEmpty)
        #expect(!AlertsOverview.isAllClear(counts: .loaded(counts()), expiry: .loaded(noExpiry), stalled: .loaded(noStalled), needs: .loading, canViewCosts: false))
        #expect(AlertsOverview.isAllClear(counts: .loaded(counts()), expiry: .loaded(noExpiry), stalled: .loaded(noStalled), needs: try needs(""), canViewCosts: false))
    }
}
