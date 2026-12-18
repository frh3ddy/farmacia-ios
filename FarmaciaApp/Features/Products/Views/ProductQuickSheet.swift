import SwiftUI
import FarmaciaKit

// MARK: - Product Quick Sheet (Productos board)
//
// A row opens this instead of the full detail: ‹ 3 de 12 › through the list on screen, the name and price, tags,
// the code, stock per store, Precio / Costo / Margen. Medium shows the top; "Ver todo" goes large, where
// "Abrir producto completo" hands over to the detail. Cost and margin only for `canViewCosts`.
// Large adds Lotes (owner/manager) and Actividad reciente. The bottom bar has Ajustar and Recibir: each presents from its own
// button (a sheet on one, a full-screen cover on the other), never both on the sheet itself. Pausar/Reanudar stay in the detail.

struct ProductQuickSheet: View {
    let products: [Product]
    @Binding var selection: String?
    @Binding var detent: PresentationDetent
    let storeName: String
    let currentLocationId: String?
    var canViewCosts = false
    var canSeeLots = false
    let onOpenFull: (Product) -> Void
    /// The product after a write (Ajustar / Recibir), so the list row follows.
    var onProductUpdated: ((Product) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var stores: [StoreStock] = []
    @State private var storesLoaded = false
    /// The list's product has no cost; this is `GET /products/:id`, fetched for roles that see costs.
    @State private var detail: Product?
    @StateObject private var batches = ProductBatchViewModel()
    @StateObject private var activity = ProductActivityViewModel()
    @StateObject private var inventory = InventoryViewModel()
    @State private var adjusting: AdjustmentType?
    @State private var isReceiving = false

    private var product: Product? { products.first { $0.id == selection } }
    private var pager: ProductPager { ProductPager(ids: products.map(\.id), current: selection ?? "") }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let product {
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Space.s5) {
                        titleBlock(product)
                        storesCard(product)
                        moneyCard(detail?.id == product.id ? detail ?? product : product)
                        if detent == .large {
                            if canSeeLots { lotsCard }
                            activityCard
                        }
                        if detent == .large {
                            Button { onOpenFull(product) } label: {
                                Label("Abrir producto completo", systemImage: "chevron.right")
                                    .labelStyle(TrailingIconLabelStyle())
                                    .font(.headline)
                                    .foregroundStyle(Color.ds.ink)
                                    .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                            }
                        }
                    }
                    .padding(.horizontal, DS.Space.gutterList)
                    .padding(.bottom, DS.Space.s7)
                }
                .task(id: product.id) { await load(product.id) }
                .safeAreaInset(edge: .bottom) { actionBar(detail?.id == product.id ? detail ?? product : product) }
            } else {
                Spacer()
            }
        }
        .background(Color.ds.paper)
    }

    private func load(_ id: String) async {
        storesLoaded = false
        detail = nil
        async let fresh = loadDetail(id)
        async let lots: Void = canSeeLots ? batches.loadBatches(productId: id, locationId: currentLocationId ?? "") : ()
        async let history: Void = activity.loadActivity(productId: id, locationId: currentLocationId ?? "")
        stores = await APIClient.shared.storeStock(productId: id)
        storesLoaded = true
        detail = await fresh
        _ = await (lots, history)
    }

    /// After Ajustar / Recibir: fresh stock and product, and the list row follows.
    private func refreshAfterWrite() async {
        guard let id = selection else { return }
        await load(id)
        if let detail { onProductUpdated?(detail) }
    }

    private func loadDetail(_ id: String) async -> Product? {
        guard let locationId = currentLocationId else { return nil }
        let response: ProductDetailResponse? = try? await APIClient.shared.request(
            endpoint: .getProduct(id: id), queryParams: ["locationId": locationId])
        return response?.data
    }

    // MARK: Lotes, Actividad, actions

    private var lotsCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            CapLabel("Lotes")
            if batches.batches.isEmpty {
                Text(batches.isLoading ? "Cargando…" : "Sin lotes").font(.subheadline).foregroundStyle(Color.ds.muted)
            }
            ForEach(batches.batches.prefix(3)) { lot in
                Text(QuickLotLine.text(batchNumber: lot.batchNumber, quantity: lot.quantity, expiry: lot.expiryDate,
                                       unitCost: lot.unitCost, canViewCosts: canViewCosts))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Color.ds.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s5)
        .dsCardBackground()
    }

    private var activityCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            CapLabel("Actividad reciente")
            let items = activity.combinedActivity
            if items.isEmpty {
                Text(activity.isLoading ? "Cargando…" : "Sin movimientos aún").font(.subheadline).foregroundStyle(Color.ds.muted)
            }
            ForEach(items.prefix(3)) { item in
                Text("\(item.title) · \(item.subtitle)")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Color.ds.ink2).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s5)
        .dsCardBackground()
    }

    private func actionBar(_ product: Product) -> some View {
        let canAdd = StockEntry.canAdd(soldOnlyAtLocationId: product.soldOnlyAtLocationId, currentLocationId: currentLocationId)
        return VStack(spacing: DS.Space.s4) {
            Text("Los movimientos se registran en \(storeName). Para otra sucursal, cambia de tienda arriba.")
                .font(.footnote).foregroundStyle(Color.ds.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: DS.Space.s4) {
                Menu {
                    Button { adjusting = .damage } label: { Label("Daño", systemImage: "exclamationmark.triangle") }
                    Button { adjusting = .expired } label: { Label("Vencido", systemImage: "calendar.badge.exclamationmark") }
                    if canAdd {
                        Button { adjusting = .found } label: { Label("Encontrado", systemImage: "magnifyingglass") }
                        Button { adjusting = .returnType } label: { Label("Devolución", systemImage: "arrow.uturn.backward") }
                    }
                    Button { adjusting = .countCorrection } label: { Label("Corrección de Conteo", systemImage: "number") }
                    Button { adjusting = .theft } label: { Label("Robo", systemImage: "lock.slash") }
                    Button { adjusting = .writeOff } label: { Label("Baja", systemImage: "xmark.circle") }
                } label: {
                    Text("Ajustar").font(.headline).foregroundStyle(Color.ds.ink)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.card))
                }
                .sheet(item: $adjusting) { type in
                    AdjustmentFormView(adjustmentType: type, viewModel: inventory, product: product,
                                       onComplete: { Task { await refreshAfterWrite() } })
                }
                if canAdd {
                    Button { isReceiving = true } label: {
                        Text("Recibir en \(storeName)").font(.headline).foregroundStyle(Color.ds.card)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.card))
                    }
                    .fullScreenCover(isPresented: $isReceiving) {
                        ReceiveInventoryFormView(viewModel: inventory, product: product,
                                                 onComplete: { _ in Task { await refreshAfterWrite() } })
                    }
                }
            }
        }
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.vertical, DS.Space.s4)
        .background(Color.ds.paper)
        .task { await inventory.loadSuppliers() }
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: DS.Space.s4) {
            Button { selection = pager.previous } label: { Image(systemName: "chevron.left") }
                .disabled(pager.previous == nil)
                .accessibilityLabel("Producto anterior")
            Text(pager.position ?? "")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Color.ds.muted)
            Button { selection = pager.next } label: { Image(systemName: "chevron.right") }
                .disabled(pager.next == nil)
                .accessibilityLabel("Producto siguiente")
            Spacer()
            Button(detent == .large ? "Ver menos" : "Ver todo") {
                withAnimation { detent = detent == .large ? .medium : .large }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ds.ink)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.ds.ink)
                    .frame(width: DS.minTapSize - 8, height: DS.minTapSize - 8)
                    .background(Color.ds.line2, in: .circle)
            }
            .accessibilityLabel("Cerrar")
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(Color.ds.ink)
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s6)
        .padding(.bottom, DS.Space.s4)
    }

    private func tags(_ product: Product) -> ProductRowTags? {
        ProductRowTags.make(.init(
            baseName: product.baseName,
            strength: product.medicationDefinition?.strength,
            form: product.medicationDefinition?.form,
            size: product.size,
            isSterile: product.isSterile,
            pieces: product.pieces,
            presentation: product.presentation,
            laboratory: product.laboratory?.name))
    }

    private func titleBlock(_ product: Product) -> some View {
        let tags = tags(product)
        return VStack(alignment: .leading, spacing: DS.Space.s3) {
            HStack(alignment: .firstTextBaseline) {
                Text(tags?.title ?? product.displayName)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                Spacer()
                if let price = product.sellingPrice {
                    Text(ReportFormat.currency(price)).font(.title2.monospacedDigit().weight(.semibold))
                }
            }
            if let tags, !tags.tags.isEmpty {
                FlowLayout(spacing: DS.Space.s1) {
                    ForEach(tags.tags, id: \.self) { tag in
                        Text(tag).font(.caption).foregroundStyle(Color.ds.muted).padding(.horizontal, 6)
                            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.ds.line, lineWidth: DS.hairline) }
                    }
                }
            }
            codeLine(product)
        }
    }

    private func codeLine(_ product: Product) -> some View {
        let code = product.gtin
        var line = Text("")
        if let code {
            let parts = BarcodeTail.split(code)
            line = Text(parts.head) + Text(parts.tail).fontWeight(.bold).foregroundStyle(Color.ds.ink2)
        }
        let rest = [product.sku.map { "SKU \($0)" }].compactMap { $0 }.joined(separator: " · ")
        return (line + Text(code != nil && !rest.isEmpty ? " · " : "") + Text(rest))
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Color.ds.muted)
            .lineLimit(1)
    }

    private func storesCard(_ product: Product) -> some View {
        let rows = StoreStock.rows(stores, currentLocationId: currentLocationId)
        return VStack(spacing: 0) {
            HStack {
                CapLabel("Existencias por sucursal")
                Spacer()
                if rows.count > 1 {
                    Text("Total \(rows.reduce(0) { $0 + $1.quantity }) uds")
                        .font(.subheadline).foregroundStyle(Color.ds.muted)
                }
            }
            .padding(DS.Space.s5)
            if rows.isEmpty {
                storeRow(name: storeName, quantity: product.totalInventory ?? 0, pace: pace(product), current: true)
            } else {
                ForEach(rows) { row in
                    Divider().overlay(Color.ds.line2)
                    storeRow(name: row.name, quantity: row.quantity, pace: row.isCurrent ? pace(product) : nil, current: row.isCurrent)
                }
            }
        }
        .dsCardBackground()
    }

    private func pace(_ product: Product) -> String? {
        StorePace.text(typical: product.stockAlert?.typicalOnHand, perDay: product.stockAlert?.rate)
    }

    private func storeRow(name: String, quantity: Int, pace: String?, current: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline).foregroundStyle(Color.ds.ink)
                if let pace { Text(pace).font(.subheadline).foregroundStyle(Color.ds.muted) }
            }
            Spacer()
            Text(quantity == 1 ? "1 ud" : "\(quantity) uds").font(.title3.monospacedDigit()).foregroundStyle(Color.ds.ink)
        }
        .padding(DS.Space.s5)
        .background(current ? Color.ds.line2.opacity(0.5) : Color.clear)
    }

    @ViewBuilder
    private func moneyCard(_ product: Product) -> some View {
        HStack(alignment: .top) {
            moneyCell("Precio", product.sellingPrice.map { ReportFormat.currency($0) })
            if canViewCosts {
                moneyCell("Costo", product.averageCost.map { ReportFormat.currency($0) })
                moneyCell("Margen", product.profitMargin.map { "\(Int($0.rounded()))%" })
            }
        }
        .padding(DS.Space.s5)
        .dsCardBackground()
    }

    private func moneyCell(_ title: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            CapLabel(title)
            Text(value ?? "—").font(.title3.monospacedDigit().weight(.semibold)).foregroundStyle(Color.ds.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: DS.Space.s3) { configuration.title; configuration.icon.font(.caption.weight(.semibold)) }
    }
}
