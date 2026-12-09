import SwiftUI
import FarmaciaKit

// MARK: - Filter / Sort enums (file scope — used by both the view and the view model)

// Cases, visibility per role and empty-state text live in FarmaciaKit.
extension ProductFilter {
    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .lowStock: return "exclamationmark.triangle"
        case .outOfStock: return "xmark.circle"
        case .inStock: return "checkmark.circle"
        case .atRisk: return "exclamationmark.octagon"
        case .expiringSoon: return "clock.badge.exclamationmark"
        case .lowMargin: return "percent"
        case .paused: return "pause.circle"
        case .archived: return "archivebox"
        }
    }
}

enum ProductSortOption: String, CaseIterable {
    case name = "Nombre"
    case stockAsc = "Stock (Low)"
    case stockDesc = "Stock (High)"
    case margin = "Margen"
    case priceAsc = "Precio (Menor)"
    case priceDesc = "Precio (Mayor)"
}

// Cards (default) or the dense rows; each phone remembers its choice.
enum ProductsLayout: String, CaseIterable {
    case cards = "Tarjetas"
    case list = "Lista"
}

// MARK: - Products Sheet
// What Productos presents, on one `sheet(item:)`: a new product, or the scan
// flow (which itself goes on to the candidates or a new product with the
// scanned SKU — see ScanFlowSheet). One item, so the sheet and its data land in
// the same transaction, and two sheets can never compete for the screen.
private enum ProductsSheet: Identifiable {
    case newProduct
    case scan

    var id: String {
        switch self {
        case .newProduct: "newProduct"
        case .scan: "scan"
        }
    }
}

// MARK: - Products View
// Search-first (ProductsScreen): staff search or scan, they don't scroll the
// catalog. The start screen shows the chips with counts and the products opened
// recently on this phone; a chip opens its short list; Ver todo opens the full
// catalog with its sort options and layout switch.

struct ProductsView: View {
    @EnvironmentObject var authManager: AuthManager
    @StateObject private var viewModel = ProductsViewModel()
    @StateObject private var agingViewModel = ProductsAgingViewModel()
    @StateObject private var expiringViewModel = ExpiringProductsViewModel()
    @State private var sheet: ProductsSheet?
    @State private var offlineQueue = OfflineQueueManager.shared
    @State private var searchText = ""
    /// nil: the start screen. `.all` is Ver todo (the full catalog).
    @State private var activeFilter: ProductFilter?
    @State private var sortOption: ProductSortOption = .name
    @AppStorage("productsLayout") private var layout: ProductsLayout = .cards

    // A scanned product opens here (the scan flow closes its sheet first)
    @State private var scannedProduct: Product? = nil
    @State private var navigateToScannedProduct = false
    
    /// Tab-switch refresh trigger (set by MainTabView)
    var refreshTrigger: UUID = UUID()

    /// What the list shows. Changing it (typing, clearing the search, picking a chip,
    /// switching location or tab) cancels the previous load task and starts the next one.
    private struct ListLoadKey: Equatable {
        let locationId: String?
        /// nil: the start screen (no list request).
        let query: ProductListQuery?
        let refresh: UUID
    }

    private var listLoadKey: ListLoadKey {
        let locationId = authManager.currentLocation?.id
        return ListLoadKey(
            locationId: locationId,
            // Coerced here too, so a store switch never sends a chip the new role can't use
            // (the onChange below then moves the selection itself back to Todos). Pausados
            // isn't coerced away: its chip only shows when the server knows the filter.
            query: ProductsScreen.query(
                locationId: locationId,
                search: searchText,
                filter: activeFilter.map { .coerced($0, canViewCosts: authManager.canViewCosts, showsPaused: true,
                                                    showsArchived: authManager.isOwner) }
            ),
            refresh: refreshTrigger
        )
    }
    
    // MARK: - Computed products
    // Note: name/SKU filtering is handled server-side via the `search` query param.
    // Stock/risk/margin filtering + sorting live in ProductsViewModel — recomputed
    // only when inputs change, NOT on every SwiftUI render. Read viewModel.filteredProducts.
    
    /// The ids behind the En Riesgo / Por Vencer chips (other filters don't use them).
    private func riskSet(for filter: ProductFilter) -> RiskSet {
        switch filter {
        case .atRisk: return agingViewModel.atRisk
        case .expiringSoon: return expiringViewModel.expiring
        default: return .loading
        }
    }

    /// True while the user is typing a search — hides the filter chips
    /// and summary section so results get priority on screen.
    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }
    
    
    // Square bulk sync
    @State private var isSyncingToSquare = false
    @State private var syncResultMessage: String?
    @State private var showSyncResult = false

    // Catalog warm-up banner — delayed so a warm-up that finishes almost
    // instantly (already-cached catalog) never flashes the indicator.
    @State private var showSyncBanner = false
    @State private var syncBannerDelayTask: Task<Void, Never>? = nil

    var body: some View {
        NavigationStack {
            Group {
                // Whole-screen states are for the plain catalog; a search or chip
                // with no matches keeps the list (and its chips) on screen.
                if listLoadKey.query == nil {
                    homeList
                } else if viewModel.isCatalog && viewModel.isLoading && viewModel.products.isEmpty {
                    loadingView
                } else if viewModel.isCatalog && viewModel.products.isEmpty && !viewModel.loadFailed {
                    emptyStateView
                } else {
                    productsList
                }
            }
            .navigationTitle("Productos")
            .storeSwitcherToolbar()
            .toolbar {
                // Activity history (left)
                ToolbarItem(placement: .topBarLeading) {
                    if authManager.canManageInventory {
                        NavigationLink {
                            GlobalActivityHistoryView()
                        } label: {
                            Image(systemName: "clock.arrow.circlepath")
                        }
                        .accessibilityLabel("Historial de Actividad")
                    }
                }

                // Sort + Purchase Order + Add (right)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // Barcode scanner
                    Button {
                        sheet = .scan
                    } label: {
                        Image(systemName: "barcode.viewfinder")
                    }
                    .accessibilityLabel("Escanear Código de Barras")

                    // Sort menu (Ver todo only: search and chip lists keep the server's order).
                    // Uses Picker to avoid SwiftUI Menu+ForEach first-item bug.
                    if listLoadKey.query?.isCatalog == true {
                        Menu {
                            Picker("Ordenar por", selection: $sortOption) {
                                ForEach(ProductSortOption.allCases, id: \.self) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down.circle")
                        }
                        .accessibilityLabel("Ordenar")
                    }

                    // Add product
                    if authManager.isOwner || authManager.isManager {
                        Button {
                            sheet = .newProduct
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Agregar Producto")
                    }
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Nombre, SKU o últimos dígitos")
            .onChange(of: sortOption) { _, newSort in
                viewModel.setSort(newSort)
            }
            .onChange(of: authManager.canViewCosts) { _, canViewCosts in
                // e.g. switched to a store where this employee is a cashier: no hidden chip stays active
                activeFilter = activeFilter.map { .coerced($0, canViewCosts: canViewCosts, showsPaused: true,
                                                         showsArchived: authManager.isOwner) }
            }
            .onChange(of: authManager.isOwner) { _, isOwner in
                // Archivados is the owner's only.
                activeFilter = activeFilter.map { .coerced($0, canViewCosts: authManager.canViewCosts, showsPaused: true,
                                                         showsArchived: isOwner) }
            }
            .onChange(of: viewModel.isWarmingCache) { _, isWarming in
                syncBannerDelayTask?.cancel()
                if isWarming {
                    syncBannerDelayTask = Task {
                        try? await Task.sleep(nanoseconds: 1_000_000_000) // 1s
                        guard !Task.isCancelled else { return }
                        showSyncBanner = true
                    }
                } else {
                    showSyncBanner = false
                }
            }
            .onChange(of: offlineQueue.pendingCount) { oldValue, newValue in
                // A queued write just synced (e.g. a product created offline):
                // reload, so it shows up without a manual refresh.
                if newValue < oldValue {
                    Task { await loadProducts() }
                }
            }
            .refreshable {
                async let products: () = loadProducts()
                async let aging: () = loadAgingData()
                _ = await (products, aging)
            }
            .fullScreenCover(item: $sheet) { sheet in
                switch sheet {
                case .newProduct:
                    CreateProductView(onCreated: viewModel.upsertProduct)
                case .scan:
                    ScanFlowSheet(
                        lookup: lookupScannedCode,
                        canManageInventory: authManager.canManageInventory,
                        onOpen: { product in
                            scannedProduct = product
                            navigateToScannedProduct = true
                        },
                        onCreated: viewModel.upsertProduct,
                        onStockChanged: { product in
                            Task { await refreshRow(product) }
                        }
                    )
                }
            }
            .navigationDestination(isPresented: $navigateToScannedProduct) {
                if let product = scannedProduct {
                    ProductDetailView(
                        product: product,
                        onProductUpdated: { updatedProduct in
                            viewModel.updateProduct(updatedProduct)
                        },
                        onProductArchived: { _ in viewModel.productArchived(product) },
                        onProductMerged: { viewModel.removeProduct(id: $0) }
                    )
                }
            }
            .task(id: listLoadKey) {
                if listLoadKey.query?.search != nil {
                    // Debounce typing: the next keystroke cancels this task during the sleep.
                    do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                }
                await loadProducts()
            }
            .onChange(of: authManager.currentLocation?.id) {
                // Nothing from the previous store (or role) shows while this one loads.
                agingViewModel.reset()
                expiringViewModel.reset()
            }
            .task(id: authManager.currentLocation?.id) {
                await loadAgingData()
            }
            // Docked outside the List's own content (rather than as a Section row)
            // so it never inserts/removes a row — which was reflowing every row
            // below it and producing a visible jump each time cache warm-up
            // toggled on/off, e.g. right after popping back from ProductDetailView.
            .safeAreaInset(edge: .bottom) {
                if showSyncBanner {
                    syncBanner
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: showSyncBanner)
            .overlay(alignment: .bottom) { ToastBanner(text: viewModel.toast, dismiss: viewModel.dismissToast) }
            .animation(.easeInOut(duration: 0.25), value: viewModel.toast)
            .alert("Sincronización Square", isPresented: $showSyncResult) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(syncResultMessage ?? "")
            }
            .alert("Error", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) {}
                Button("Reintentar") {
                    Task {
                        await loadProducts()
                    }
                }
            } message: {
                Text(viewModel.errorMessage)
            }
        }
    }
    
    // MARK: - Loading View
    
    private var loadingView: some View {
        VStack(spacing: DS.Spacing.l) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Cargando productos...")
                .foregroundStyle(.secondary)
        }
    }
    
    // MARK: - Empty State View
    
    private var emptyStateView: some View {
        ContentUnavailableView {
            Label("Sin productos", systemImage: "shippingbox")
        } description: {
            Text("Los productos de Square aparecerán aquí. También puedes crearlos a mano.")
        } actions: {
            if authManager.isOwner || authManager.isManager {
                Button {
                    sheet = .newProduct
                } label: {
                    Label("Crear Producto", systemImage: "plus")
                        .font(.headline)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
    
    // MARK: - Products List
    
    private var productsList: some View {
        List {
            if !isSearching {
                chipsSection(showsLayout: true)
            }

            // Products Section
            Section {
                if viewModel.filteredProducts.isEmpty && viewModel.isLoading {
                    ProgressView("Cargando productos...")
                        .frame(maxWidth: .infinity, minHeight: 240)
                        .listRowBackground(Color.clear)
                } else if viewModel.filteredProducts.isEmpty && viewModel.loadFailed {
                    // Not "no matches": this list didn't load.
                    AppEmptyStateView(
                        title: "No Disponible",
                        systemImage: "wifi.exclamationmark",
                        message: "No se pudo cargar esta lista. Desliza hacia abajo para reintentar."
                    )
                    .frame(minHeight: 240)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } else if viewModel.filteredProducts.isEmpty {
                    // Distinct from the catalog-wide empty state above this
                    // Group's other branch — this is "no results for the
                    // current search/filter", not "no products at all".
                    AppEmptyStateView(
                        title: "Sin Resultados",
                        systemImage: "magnifyingglass",
                        message: "Ningún producto coincide con tu búsqueda o filtro."
                    )
                    .frame(minHeight: 240)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(viewModel.filteredProducts) { product in
                        Group {
                            if activeFilter == .archived {
                                archivedRow(product)
                            } else {
                                NavigationLink {
                                    productDetail(product)
                                } label: {
                                    switch layout {
                                    case .cards:
                                        ProductCard(
                                            product: product,
                                            riskLevel: agingViewModel.productRiskLevels[product.id],
                                            canViewCosts: authManager.canViewCosts
                                        )
                                    case .list:
                                        ProductRow(
                                            product: product,
                                            riskLevel: agingViewModel.productRiskLevels[product.id],
                                            showsMargin: authManager.canViewCosts
                                        )
                                    }
                                }
                            }
                        }
                        .onAppear {
                            // Infinite scroll: trigger load-more when near the end
                            if product.id == viewModel.filteredProducts.last?.id && viewModel.hasMore {
                                Task {
                                    await viewModel.loadMoreProducts()
                                }
                            }
                        }
                    }

                    // Loading indicator at bottom while fetching next page
                    if viewModel.isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView()
                                .padding(.vertical, DS.Spacing.s)
                            Spacer()
                        }
                    }
                }
            } header: {
                // Renders nothing (no reserved header row) unless there's
                // actually a filter/search/sort indicator to show — an empty
                // HStack here was reserving header height even with no text,
                // which read as extra dead space above the product cards.
                if (activeFilter != nil && activeFilter != .all) || !searchText.isEmpty || sortOption != .name {
                    HStack {
                        if let activeFilter, activeFilter != .all {
                            Text("\(viewModel.filteredProducts.count) \(activeFilter.rawValue)")
                        } else if !searchText.isEmpty {
                            Text("\(viewModel.filteredProducts.count) resultados")
                        }

                        Spacer()

                        if sortOption != .name && listLoadKey.query?.isCatalog == true {
                            Text("Ordenado por: \(sortOption.rawValue)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                if viewModel.totalCount > 0 {
                    Text("Mostrando \(viewModel.products.count) de \(viewModel.totalCount) productos")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        // insetGrouped adds its own gap between Sections on top of row insets —
        // that's what was creating the large empty band above the product
        // cards. Compact it so the info block sits close to the list.
        .listSectionSpacing(.compact)
        // Cards: a gap between rows, so each product sits in its own rounded cell.
        .listRowSpacing(layout == .cards ? DS.Spacing.m : nil)
    }

    // MARK: - Start Screen
    // No search, no chip: the chips with counts and the products opened recently on
    // this phone (from the cache, so it works offline). No list request.

    private var homeList: some View {
        List {
            chipsSection(showsLayout: false)

            Section("Recientes") {
                if viewModel.recents.isEmpty {
                    Text("Busca o escanea un producto. Los que abras aparecerán aquí.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.recents) { product in
                        NavigationLink {
                            productDetail(product)
                        } label: {
                            ProductRow(
                                product: product,
                                riskLevel: agingViewModel.productRiskLevels[product.id],
                                showsMargin: authManager.canViewCosts
                            )
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        // Coming back from a product: it's now the most recent.
        .onAppear { viewModel.refreshRecents() }
    }

    private func productDetail(_ product: Product) -> some View {
        ProductDetailView(
            product: product,
            onProductUpdated: { updatedProduct in
                viewModel.updateProduct(updatedProduct)
            },
            onProductArchived: { _ in viewModel.productArchived(product) },
                        onProductMerged: { viewModel.removeProduct(id: $0) }
        )
    }

    /// Archivados (owner): no detail, just Desarchivar. The product comes back to the
    /// catalog (and the phone's cache) with the next sync.
    private func archivedRow(_ product: Product) -> some View {
        HStack {
            ProductRow(product: product, showsMargin: authManager.canViewCosts)
            Button("Desarchivar") {
                Task { await viewModel.unarchive(product) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    // MARK: - Catalog Warm-Up Banner

    /// Non-blocking background sync indicator. The scanner's level-2 server
    /// exact search covers products not yet cached, so the user can keep
    /// working normally while this runs.
    private var syncBanner: some View {
        HStack(spacing: 6) {
            ProgressView()
                .scaleEffect(0.7)
            Text("Sincronizando catálogo... (\(viewModel.warmUpProgress) de \(viewModel.totalCount))")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, DS.Spacing.s)
        .background(.bar)
    }

    // MARK: - Filter Chips
    // Compact single-row chips — this is the only "attention" surface left in
    // the list body (each chip's badge count/color mirrors what a separate
    // attention banner used to spell out). Dashboard owns cross-tab alerting.

    /// Chips, stats, the local-sync row and Ver todo share one Section —
    /// insetGrouped List style adds its own gap *between* Sections, so
    /// splitting these into separate Sections was stacking that gap.
    private func chipsSection(showsLayout: Bool) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 0) {
                if showsLayout {
                    Picker("Vista", selection: $layout) {
                        ForEach(ProductsLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.bottom, DS.Spacing.m)
                }

                filterChips
                    .padding(.bottom, DS.Spacing.s)

                verTodoButton
                    .padding(.bottom, DS.Spacing.xs)

                if let summary = viewModel.syncSummary {
                    statsRow(summary)
                }

                if viewModel.counts.local > 0 {
                    localSyncRow
                        .padding(.top, 6)
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowBackground(Color.clear)
    }

    /// Opens the full catalog (rare: shelf counts); tapping again goes back to the start screen.
    private var verTodoButton: some View {
        let showsAll = activeFilter == .all
        let total = viewModel.counts.total
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                activeFilter = showsAll ? nil : .all
            }
        } label: {
            Label(showsAll ? "Ocultar lista completa" : (total > 0 ? "Ver todo (\(total))" : "Ver todo"),
                  systemImage: showsAll ? "chevron.up" : "list.bullet")
                .font(.subheadline)
                .frame(minHeight: DS.minTapSize)
        }
        .buttonStyle(.borderless)
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(ProductFilter.chips(canViewCosts: authManager.canViewCosts,
                                            showsPaused: viewModel.counts.paused != nil,
                                            showsArchived: authManager.isOwner), id: \.self) { filter in
                    filterChip(filter)
                }
            }
            .padding(.vertical, DS.Spacing.xxs)
        }
    }

    private func filterChip(_ filter: ProductFilter) -> some View {
        let isActive = activeFilter == filter
        let count = filterCount(for: filter)

        return Button {
            // Tapping the open chip again goes back to the start screen.
            withAnimation(.easeInOut(duration: 0.2)) {
                activeFilter = isActive ? nil : filter
            }
        } label: {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: filter.icon)
                Text(filter.rawValue)
                    .fontWeight(.medium)

                if filter.showsCount {
                    Text(count.map(String.init) ?? "—")
                        .fontWeight(.bold)
                        .padding(.horizontal, DS.Spacing.xs)
                        .padding(.vertical, 1)
                        .background(
                            isActive ? Color.white.opacity(0.3) : filter.tone.color.opacity(0.15),
                            in: .rect(cornerRadius: DS.Radius.s)
                        )
                }
            }
            .font(.caption2)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(isActive ? filter.tone.color : Color(.systemGray6), in: .capsule)
            .foregroundStyle(isActive ? Color.white : Color.primary)
            // Looks compact; still a full-size tap target.
            .frame(minHeight: DS.minTapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// nil while the chip's ids or counts are loading or failed to load (shown as "—").
    private func filterCount(for filter: ProductFilter) -> Int? {
        if filter != .atRisk && filter != .expiringSoon && !viewModel.countsKnown { return nil }
        switch filter {
        case .all: return viewModel.totalCount
        case .lowStock: return viewModel.counts.lowStock
        case .outOfStock: return viewModel.counts.outOfStock
        case .inStock: return viewModel.counts.inStock
        case .atRisk, .expiringSoon: return riskSet(for: filter).count
        case .lowMargin: return viewModel.counts.lowMargin
        case .paused: return viewModel.counts.paused
        case .archived: return nil
        }
    }

    // MARK: - Stats Row
    // Replaces the old 3-column summary card. Sits right below the filter
    // chips (not the footer) so it's visible without scrolling past the
    // whole product list.

    private func statsRow(_ summary: String) -> some View {
        Text(summary)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Local Sync Row
    // Only appears when there's actually something unsynced to act on.

    private var localSyncRow: some View {
        Button {
            Task { await syncLocalProductsToSquare() }
        } label: {
            HStack(spacing: DS.Spacing.s) {
                if isSyncingToSquare {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundStyle(Tone.caution.color)
                }

                let localCount = viewModel.counts.local
                Text("\(localCount) producto\(localCount == 1 ? "" : "s") local\(localCount == 1 ? "" : "es") sin sincronizar")
                    .font(.caption)
                    .foregroundStyle(.primary)

                Spacer()

                Text("Sincronizar")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(Tone.caution.color)
            }
            .padding(.horizontal, DS.Spacing.m)
            .padding(.vertical, 10)
            .background(Tone.caution.color.opacity(0.1), in: .rect(cornerRadius: DS.Radius.l))
        }
        .buttonStyle(.plain)
        .disabled(isSyncingToSquare)
    }

    // MARK: - Actions
    
    private func loadProducts() async {
        if let query = listLoadKey.query {
            await viewModel.loadProducts(query)
        } else if let locationId = listLoadKey.locationId {
            await viewModel.loadHome(locationId: locationId)
        }
    }
    
    private func loadAgingData() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        // Independent loads — fire in parallel
        // En Riesgo is a cost view (cash tied up): cashiers neither get the chip nor the load.
        let canViewCosts = authManager.canViewCosts
        async let atRiskLoad: () = canViewCosts ? agingViewModel.loadAtRiskProducts(locationId: locationId) : ()
        async let expiringLoad: () = expiringViewModel.loadExpiringProducts(locationId: locationId)
        _ = await (atRiskLoad, expiringLoad)
    }
    
    private func syncLocalProductsToSquare() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        isSyncingToSquare = true
        
        do {
            let response: SyncToSquareResponse = try await APIClient.shared.request(
                endpoint: .syncProductsToSquare,
                body: ["locationId": locationId]
            )
            syncResultMessage = response.message ?? "Sincronización completada: \(response.data?.synced ?? 0) productos sincronizados"
            showSyncResult = true
            // Reload products to reflect updated sync status
            await loadProducts()
        } catch {
            syncResultMessage = "Error al sincronizar: \(error.localizedDescription)"
            showSyncResult = true
        }
        
        isSyncingToSquare = false
    }
    
    /// What a scanned code is: one product (open it), several (choose), or
    /// none (create one with the code as its barcode). Loaded products and the
    /// on-device cache first; the server's exact search when they can't settle it.
    /// A product matches by SKU or barcode, in every GTIN form of the code (13 or
    /// 14 digits: BarcodeLookup.codeVariants).
    /// A receive or count from the scanner changed this product's stock: refetch
    /// it for this store, so its row is current when the scanner closes.
    private func refreshRow(_ product: Product) async {
        guard let locationId = authManager.currentLocation?.id,
              let response: ProductDetailResponse = try? await APIClient.shared.request(
                  endpoint: .getProduct(id: product.id),
                  queryParams: ["locationId": locationId]
              ) else { return }
        viewModel.updateProduct(response.data)
    }

    private func lookupScannedCode(_ code: String) async -> ScanOutcome {
        let variants = BarcodeLookup.codeVariants(code)

        // LEVEL 1a: loaded products in memory (instant), then LEVEL 1b: the SwiftData
        // cache (whole catalog, indexed). Open a product only if it's the one match:
        // a barcode shared by several goes to the server, which lists them all.
        let inMemory = viewModel.products.filter {
            BarcodeLookup.matches(sku: $0.sku, gtin: $0.gtin, barcodes: $0.barcodes ?? [], variants: variants)
        }
        let cache = ProductCacheManager.shared
        var seen = Set<String>()
        let cached = variants
            .flatMap { cache.findBySku($0) + cache.findByGtin($0) }
            .filter { seen.insert($0.id).inserted }
        // The cache can know a second product with this barcode that isn't loaded yet.
        let matches = cached.count > inMemory.count ? cached : inMemory
        if BarcodeLookup.cacheDecision(matchCount: matches.count) == .open, let match = matches.first {
            return .open(match)
        }

        // LEVEL 2 + 3: Server search with exact=true (does NOT touch the product list),
        // one form at a time until one matches a SKU or barcode exactly; else the scanned code's
        // fallback results.
        guard let locationId = authManager.currentLocation?.id else { return .create }
        do {
            let found = try await BarcodeLookup.searchVariants(of: code, isExact: { $0.exactMatch == true && !$0.data.isEmpty }) {
                try await viewModel.searchExact(locationId: locationId, code: $0)
            }
            return outcome(of: found.response)
        } catch {
            // Network error — offer to create anyway
            return .create
        }
    }

    private func outcome(of response: ProductListResponse) -> ScanOutcome {
        switch BarcodeLookup.serverDecision(exactMatch: response.exactMatch, resultCount: response.data.count) {
        case .open:
            return response.data.first.map(ScanOutcome.open) ?? .create
        case .choose:
            return .choose(response.data)
        case .create:
            return .create
        }
    }
}

// MARK: - Preview

#Preview {
    ProductsView()
        .environmentObject(AuthManager.shared)
}
