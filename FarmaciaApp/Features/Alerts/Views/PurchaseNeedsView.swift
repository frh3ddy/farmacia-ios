import SwiftUI
import FarmaciaKit

/// Por pedir (board `PorPedir`, owner and manager): what to order, most urgent first. A row opens the quick sheet.
struct PurchaseNeedsView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = PurchaseNeedsViewModel()
    @State private var search = ""
    @State private var chip = PurchaseChip.needed
    @State private var sort = PurchaseSort.urgent
    @State private var supplierId: String?
    @State private var quickId: String?
    @State private var quickDetent: PresentationDetent = .quickOpen
    /// Ajustar or Recibir in the sheet: the list loads again when it closes, not under it.
    @State private var changed = false
    @State private var fullProduct: Product?
    /// "Ver todo" in the quick sheet: pushed once the sheet has closed. Pushed while it closes, the detail lost its
    /// title from the second time on.
    @State private var productAfterSheet: Product?
    @FocusState private var searchFocused: Bool

    private var locationId: String? { authManager.currentLocation?.id }

    private func storeName(_ id: String) -> String {
        authManager.availableLocations.first { $0.id == id }.map { StoreShortName.of($0.name) } ?? "otra sucursal"
    }

    /// The store this one buys through, if any.
    private var receivingStore: String? {
        viewModel.needs.value?.receivingLocationId.flatMap { id in
            authManager.availableLocations.first { $0.id == id }.map { StoreShortName.of($0.name) }
        }
    }

    var body: some View {
        let entries = viewModel.entries
        let suppliers = PurchaseList.suppliers(in: entries)
        let supplier = suppliers.first { $0.id == supplierId }
        // A supplier with nothing left to sell after a refresh is no filter.
        let found = PurchaseList.filter(entries, search: search, supplierId: supplier?.id)
        let shown = sort.sorted(found.filter { chip.includes($0.row) })
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ProductsSearchBar(text: $search, focus: $searchFocused)
                if !suppliers.isEmpty { supplierMenu(suppliers, picked: supplier).padding(.top, DS.Space.s4) }
                chips(found)
                if viewModel.needs.value != nil {
                    header(count: shown.count)
                    Text(explanation)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .padding(.horizontal, DS.Space.s1 + 1)
                        .padding(.bottom, DS.Space.s4)
                    if let cost = PurchaseList.cost(of: shown) { summary(cost, count: shown.count { $0.row.toOrder > 0 }, supplier: supplier?.name) }
                    list(shown, isFiltered: !search.isEmpty || supplier != nil)
                } else if viewModel.needs.hasFailed {
                    AlertFailure()
                } else {
                    SkeletonCard(rows: 6, hasFigure: true)
                        .padding(.top, DS.Space.s5)
                }
            }
            .padding(.horizontal, DS.Space.s6)
            .padding(.bottom, DS.Space.s7)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Color.ds.paper)
        .pullToRefresh { await load() }
        .navigationTitle(AlertsOverview.List.order.title)
        .navigationBarTitleDisplayMode(.large)
        .task { await load() }
        .alert("Sin conexión", isPresented: Binding(get: { viewModel.errorMessage != nil }, set: { if !$0 { viewModel.errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .overlay {
            Color.black.opacity(quickId == nil ? 0 : 0.22)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.2), value: quickId)
        }
        .sheet(isPresented: Binding(get: { quickId != nil }, set: { if !$0 { quickId = nil } }), onDismiss: {
            fullProduct = productAfterSheet
            productAfterSheet = nil
            guard changed else { return }
            changed = false
            Task { await load() }
        }) {
            ProductQuickSheet(
                products: shown.compactMap { viewModel.products[$0.id] },
                selection: $quickId,
                detent: $quickDetent,
                storeName: StoreShortName.of(authManager.currentLocation?.name ?? ""),
                currentLocationId: locationId,
                canViewCosts: authManager.canViewCosts,
                canSeeLots: authManager.isManager,
                onOpenFull: { product in
                    quickId = nil
                    productAfterSheet = product
                },
                onProductUpdated: { viewModel.update($0); changed = true })
            .compactProductText()
            .presentationDetents([.quickOpen], selection: $quickDetent)
            .presentationBackgroundInteraction(.enabled(upThrough: .quickOpen))
            .presentationDragIndicator(.visible)
        }
        .navigationDestination(item: $fullProduct) { ProductDetailView(product: $0) }
    }

    private func load() async {
        guard let locationId else { return }
        await viewModel.load(locationId: locationId)
    }

    // MARK: - Filters

    private func supplierMenu(_ suppliers: [PurchaseList.SupplierOption], picked: PurchaseList.SupplierOption?) -> some View {
        Menu {
            Picker("Proveedor", selection: $supplierId) {
                Text("Todos los proveedores").tag(String?.none)
                ForEach(suppliers) { Text("\($0.name) · \($0.products)").tag(Optional($0.id)) }
            }
        } label: {
            HStack(spacing: DS.Space.s3) {
                Image(systemName: "building.2").foregroundStyle(Color.ds.muted)
                Text("Proveedor").foregroundStyle(Color.ds.muted)
                Text(picked?.name ?? "Todos")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Color.ds.muted)
            }
            .font(.subheadline)
            .padding(.horizontal, DS.Space.s5)
            .frame(minHeight: DS.minTapSize)
            .dsCardBackground()
        }
        .accessibilityLabel("Proveedor")
        .accessibilityValue(picked?.name ?? "Todos")
    }

    private func chips(_ found: [PurchaseEntry]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: DS.Space.s3) {
                ForEach(PurchaseChip.allCases, id: \.self) { option in
                    BoardChip(title: "\(option.label)  \(found.count { option.includes($0.row) })", isOn: chip == option) { chip = option }
                }
            }
        }
        .scrollIndicators(.hidden)
        .padding(.top, DS.Space.s3)
    }

    private func header(count: Int) -> some View {
        HStack(spacing: DS.Space.s4) {
            Menu {
                Picker("Ordenar por", selection: $sort) {
                    ForEach(PurchaseSort.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } label: {
                HStack(spacing: DS.Space.s2) {
                    CapLabel(sort.label)
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Color.ds.muted)
                }
                .frame(minHeight: DS.minTapSize)
            }
            .accessibilityLabel("Cambiar orden, \(sort.label)")
            Rectangle().fill(Color.ds.line).frame(height: DS.hairline)
            Text(count.formatted()).font(.caption).monospaced().foregroundStyle(Color.ds.muted)
        }
        .padding(.horizontal, DS.Space.s1 + 1)
    }

    private var buysForOthers: Bool { viewModel.needs.value?.suppliesLocationIds.isEmpty == false }

    private var explanation: String {
        switch chip {
        case .out: return buysForOthers ? "En cero, aquí o en una sucursal que se surte de esta, y se venden seguido." : "En cero y se venden seguido."
        case .low: return buysForOthers ? "Se venden seguido y queda poco, aquí o en una sucursal que se surte de esta." : "Se venden seguido y queda poco."
        case .needed:
            let base = "«Pedir» completa lo que la sucursal necesita de lo que se vende seguido. Los pausados no entran."
            guard let needs = viewModel.needs.value else { return base }
            if needs.receivingLocationId != nil { return base + " Aquí no se pide al proveedor: \(receivingStore ?? "otra sucursal") recibe, envía lo que puede y pide el resto." }
            if needs.rows.contains(where: { !$0.forOthers.isEmpty }) { return base + " Incluye lo que les falta a las otras sucursales: aquí se recibe a proveedores." }
            return base
        }
    }

    // MARK: - List

    private func summary(_ cost: PurchaseList.Cost, count: Int, supplier: String?) -> some View {
        let others = cost.others.map { "incluye \(money($0.value)) para \(storeName($0.key))" }.sorted()
            + (cost.missing > 0 ? ["\(cost.missing) sin costo"] : [])
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(Text("Por pedir").fontWeight(.semibold)) · \(count == 1 ? "1 producto" : "\(count) productos")\(supplier.map { " de \($0)" } ?? "")")
            (Text("~\(money(cost.total)) a costo").fontWeight(.semibold)
             + Text(others.map { " · \($0)" }.joined()).foregroundStyle(Color.ds.muted))
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(Color.ds.ink)
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.card))
        .padding(.bottom, DS.Space.s4)
    }

    private func money(_ value: Decimal) -> String { ReportFormat.currency(NSDecimalNumber(decimal: value).doubleValue) }

    @ViewBuilder
    private func list(_ entries: [PurchaseEntry], isFiltered: Bool) -> some View {
        if entries.isEmpty {
            if !isFiltered {
                ContentUnavailableView("Nada por pedir", systemImage: "checkmark.circle")
            } else {
                ContentUnavailableView {
                    Label("Sin resultados", systemImage: "magnifyingglass")
                } actions: {
                    Button("Quitar filtros") { search = ""; supplierId = nil }
                }
            }
        } else {
            LazyVStack(spacing: 0) {
                ForEach(entries) { entry in
                    if entry.id != entries.first?.id { Divider() }
                    row(entry)
                }
            }
            .dsCardBackground()
            .clipShape(.rect(cornerRadius: DS.Radius.card))
        }
    }

    @ViewBuilder
    private func row(_ entry: PurchaseEntry) -> some View {
        let headline = entry.row.headline(receivingStore: receivingStore, stock: entry.stock)
        let context = entry.context(receivingStore: receivingStore, storeName: storeName)
        if let product = viewModel.products[entry.id] {
            Button {
                searchFocused = false
                quickDetent = .quickOpen
                quickId = product.id
            } label: {
                ProductBoardRow(
                    product: product, canViewCosts: authManager.canViewCosts,
                    lines: RowLines(headline: headline ?? RowHeadline(big: "—", unit: "", tone: .neutral),
                                    context: RowContext(text: context, tone: .neutral),
                                    rail: entry.row.level == .out ? .critical : .caution,
                                    price: product.sellingPrice.map { ReportFormat.currency($0) } ?? "Sin precio",
                                    costNote: entry.row.supplier?.cost.map { "costo \(ReportFormat.currency($0))" }),
                    showsStateLines: true)
            }
            .buttonStyle(.plain)
        } else {
            // Not in this store's lists nor the saved catalog.
            NavigationLink { AlertProductDestination(productId: entry.id, name: entry.row.name) } label: {
                AlertItemRow(name: entry.row.name, detail: context, figure: headline.map { "\($0.pre) \($0.big) \($0.unit)" })
            }
            .buttonStyle(.plain)
        }
    }
}
