import SwiftUI
import FarmaciaKit

// MARK: - Product Inventory Card
// Stock here, its alert or pause, and the other stores' stock.

struct ProductInventoryCard: View {
    let product: Product
    let locationName: String?
    let currentLocationId: String?
    let storeStock: [StoreStock]
    let storeStockLoaded: Bool
    /// Stores this employee can see: how many placeholder rows to show while loading.
    let knownLocations: Int
    /// Units past their date here; 0 when unknown.
    var expiredUnits = 0

    @EnvironmentObject private var authManager: AuthManager

    private var expectsStoreStock: Bool {
        StoreStock.isExpected(tracksInventory: product.tracksInventory,
                              soldOnlyAtLocationId: product.soldOnlyAtLocationId)
    }

    var body: some View {
        inventoryCard
    }

    private var inventoryCard: some View {
        let here = product.totalInventory ?? 0
        return TitledCard(title: locationName.map { "Inventario · \($0)" } ?? "Inventario") {
            Text("AQUÍ")
                .font(.caption2.bold())
                .fixedSize()
                .padding(.horizontal, DS.Spacing.s)
                .padding(.vertical, DS.Spacing.xxs)
                .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.m))
                .accessibilityLabel("Sucursal actual")
        } content: {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                // Rate and days of cover beside the number (under it only when they don't fit).
                let pace = StockPace.text(stock: here, perDay: product.stockAlert?.rate, expired: expiredUnits)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                        stockNumber(here)
                        Spacer(minLength: DS.Spacing.m)
                        if let pace { paceText(pace).fixedSize() }
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        stockNumber(here)
                        if let pace { paceText(pace) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let sales = product.stockAlert?.salesLine() {
                    // Amber when there is stock and nothing has sold in over 30 days.
                    paceText(sales, tone: StaleStock.isStale(quantity: here, lastSoldAt: product.stockAlert?.lastSoldAt)
                             ? .caution : .neutral)
                }

                let level = StockLevel(quantity: here, alert: product.stockAlert, boxes: product.boxesAvailable)
                let isPaused = product.stockAlert?.paused == true
                if let text = level.detailText {
                    StatusLabel(text, tone: level.tone, systemImage: isPaused ? "pause.circle" : level.boxesText != nil ? "shippingbox" : nil)
                        .font(.caption)
                        .fontWeight(.medium)
                    if isPaused {
                        Text("Se reanuda solo cuando recibas inventario.")
                            .font(.caption)
                            .foregroundStyle(Color.ds.muted)
                    }
                }

                if level.boxesText != nil, let boxId = product.boxProductId, authManager.canManageInventory {
                    NavigationLink("Abrir caja") { OpenBoxView(opens: boxId) }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: DS.minTapSize)
                }

                // The alerts' own rate (StockAlert.salesLine), so it matches Alertas' reason.
                otherStoresRows
            }
        }
    }

    /// The other stores' stock (tasks/other-stores-stock-epic.md). Hidden when
    /// there's none to show: offline, failed fetch, untracked, or sold only here.
    /// A store without it is a neutral "0 uds", not an alarm.
    private func stockNumber(_ quantity: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
            Text("\(quantity)")
                .font(.largeTitle)
                .bold()
                .monospaced()
                .foregroundStyle(quantity <= 0 && (product.boxesAvailable ?? 0) <= 0 ? Tone.critical.color : Color.ds.ink)
            Text(quantity == 1 ? "ud" : "uds")
                .font(.subheadline)
                .foregroundStyle(Color.ds.muted)
        }
    }

    private func paceText(_ text: String, tone: Tone = .neutral) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(tone == .neutral ? Color.ds.muted : tone.color)
    }

    @ViewBuilder
    private var otherStoresRows: some View {
        let stores = StoreStock.others(storeStock, currentLocationId: currentLocationId)
        if !storeStockLoaded && expectsStoreStock {
            Divider()
            // First load: placeholder rows, so the block visibly fills in.
            ForEach(0..<StoreStock.placeholderRows(knownLocations: knownLocations), id: \.self) { _ in
                LabeledContent("Sucursal") { Text("00 uds") }
                    .font(.subheadline)
            }
            .redacted(reason: .placeholder)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cargando existencias")
        } else if !stores.isEmpty {
            Divider()
            let here = product.totalInventory ?? 0
            ForEach(stores) { store in
                let standsOut = store.standsOut(hereQuantity: here)
                LabeledContent {
                    // Sold everywhere and none there: say so. A one-store product's zeros aren't news.
                    if store.quantity <= 0 && store.boxesText == nil && expectsStoreStock { ToneBadge("Agotado", tone: .critical) }
                    Text(store.boxesText ?? Units.text(store.quantity))
                        .monospacedDigit()
                        .fontWeight(standsOut ? .bold : .regular)
                        .foregroundStyle(standsOut ? Tone.positive.color : (store.quantity > 0 ? .primary : .secondary))
                } label: {
                    Text(store.locationName)
                }
                .font(.subheadline)
            }
        }
    }
}
