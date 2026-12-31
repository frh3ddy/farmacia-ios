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
        case .expired: return "exclamationmark.triangle"
        case .lowMargin: return "percent"
        case .paused: return "pause.circle"
        case .archived: return "archivebox"
        }
    }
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
// catalog with its sort options.

struct ProductsView: View {
    @EnvironmentObject var authManager: AuthManager
    @StateObject private var viewModel = ProductsViewModel()
    @StateObject private var agingViewModel = ProductsAgingViewModel()
    @StateObject private var expiringViewModel = ExpiringProductsViewModel()
    @State private var sheet: ProductsSheet?
    @State private var offlineQueue = OfflineQueueManager.shared
    @State private var searchText = ""
    /// The last list that finished loading: until it is the one on screen, an empty list isn't "no results" yet.
    @State private var settledKey: ListLoadKey?
    /// The search field lives in two different lists (start screen / results); a swap rebuilds it and drops the keyboard, so focus is restored.
    @FocusState private var searchFocused: Bool
    /// nil: the start screen. `.all` is Ver todo (the full catalog).
    @State private var activeFilter: ProductFilter?
    @State private var sortOption: ProductSortOption = .name
    @State private var facets = FacetSelection()
    @State private var showFilters = false
    // The quick sheet: the list it pages through (frozen when opened), the product on it, its detent,
    // and the product to push once it has closed ("Abrir producto completo").
    @State private var quickList: [Product] = []
    @State private var quickId: String?
    @State private var quickDetent: PresentationDetent = .quickOpen
    @State private var fullProduct: Product?
    /// "Ver todo" in the quick sheet, or a scanned product: pushed once that has closed. Pushed while it closes, the
    /// detail lost its title from the second time on.
    @State private var productAfterSheet: Product?
    @StateObject private var startFacets = ProductFacetsModel()
    @StateObject private var outside = OutsideChipModel()

    // A scanned product opens here (the scan flow closes its sheet first)
    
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

    /// The board's row lines for this product, from the state chosen; nil without one.
    private func rowLines(for product: Product) -> RowLines? {
        let build = ProductRowFactsBuilder.build(.init(
            stock: product.totalInventory ?? 0,
            price: product.sellingPrice ?? 0,
            cost: authManager.canViewCosts ? product.averageCost : nil,
            alert: product.stockAlert,
            lots: expiringViewModel.lots[product.id] ?? [],
            now: Date(),
            boxes: product.boxesAvailable))
        let state = ProductRowState.shown(for: activeFilter, active: build.active)
        return ProductRowLine.lines(state, build.facts, canViewCosts: authManager.canViewCosts)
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
                                                    showsArchived: authManager.isOwner) },
                facets: facets,
                sort: sortOption
            ),
            refresh: refreshTrigger
        )
    }
    
    // MARK: - Computed products
    // Note: name/SKU filtering is handled server-side via the `search` query param.
    // Stock/risk/margin filtering + sorting live in ProductsViewModel — recomputed
    // only when inputs change, NOT on every SwiftUI render. Read viewModel.filteredProducts.
    
    /// The ids behind the Por Vencer chips (other filters don't use them).
    private func riskSet(for filter: ProductFilter) -> RiskSet {
        switch filter {
        case .expiringSoon: return expiringViewModel.expiring
        case .expired: return expiringViewModel.expiring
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
                // Whole-screen states are only for "Ver todo" (the catalog). The first character of a search used to
                // hit the loading branch (the view model still held the start screen's empty catalog), which tore the
                // List down, search field and keyboard with it, until the results arrived.
                // `mainList` sits in the last branch for both the start screen and the results, one identity.
                if listLoadKey.query?.isCatalog == true && viewModel.isCatalog && viewModel.isLoading && viewModel.products.isEmpty {
                    loadingView
                } else if listLoadKey.query?.isCatalog == true && viewModel.isCatalog && viewModel.products.isEmpty && !viewModel.loadFailed {
                    emptyStateView
                } else {
                    mainList
                }
            }
            .navigationTitle("Productos")
            .storeSwitcherToolbar()
            .toolbar {
                // Sort + Purchase Order + Add (right)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // Barcode scanner
                    Button {
                        sheet = .scan
                    } label: {
                        Image(systemName: "barcode.viewfinder")
                    }
                    .accessibilityLabel("Escanear Código de Barras")

                    // Add product
                    if authManager.isOwner || authManager.isManager {
                        ToolbarAddButton("Agregar producto") { sheet = .newProduct }
                    }
                }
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
            .scrollDismissesKeyboard(.immediately)
            .pullToRefresh {
                async let products: () = loadProducts()
                async let aging: () = loadAgingData()
                _ = await (products, aging)
            }
            .fullScreenCover(item: $sheet, onDismiss: openProductAfterSheet) { sheet in
                switch sheet {
                case .newProduct:
                    CreateProductView(onCreated: viewModel.upsertProduct)
                case .scan:
                    ScanFlowSheet(
                        lookup: lookupScannedCode,
                        canManageInventory: authManager.canManageInventory,
                        onOpen: { productAfterSheet = $0 },
                        onCreated: viewModel.upsertProduct,
                        onStockChanged: { product in
                            Task { await refreshRow(product) }
                        }
                    )
                }
            }
            // The list stays usable at the resting height, so the system adds no dim there: a light one that doesn't catch touches.
            .overlay {
                Color.black.opacity(quickId != nil && quickDetent != .large ? 0.22 : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .animation(.easeInOut(duration: 0.2), value: quickId)
            }
            .sheet(isPresented: Binding(get: { quickId != nil }, set: { if !$0 { quickId = nil } }), onDismiss: openProductAfterSheet) {
                ProductQuickSheet(
                    products: quickList,
                    selection: $quickId,
                    detent: $quickDetent,
                    storeName: StoreShortName.of(authManager.currentLocation?.name ?? ""),
                    currentLocationId: authManager.currentLocation?.id,
                    canViewCosts: authManager.canViewCosts,
                    canSeeLots: authManager.isOwner || authManager.isManager,
                    onOpenFull: { product in
                        quickId = nil
                        productAfterSheet = product
                    },
                    onProductUpdated: { viewModel.updateProduct($0) })
                .compactProductText()
                .presentationDetents([.quickOpen], selection: $quickDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: .quickOpen))
                .presentationDragIndicator(.visible)
            }
            .navigationDestination(item: $fullProduct) { productDetail($0) }
            .sheet(isPresented: $showFilters) {
                ProductFiltersSheet(
                    storeName: StoreShortName.of(authManager.currentLocation?.name ?? "la sucursal"),
                    states: ProductFilter.stateList(canViewCosts: authManager.canViewCosts,
                                                    showsPaused: viewModel.counts.paused != nil,
                                                    showsArchived: authManager.isOwner),
                    stateCount: { filterCount(for: $0) },
                    locationId: authManager.currentLocation?.id,
                    search: searchText,
                    filter: $activeFilter,
                    facetSelection: $facets)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .task(id: OutsideKey(search: searchText.trimmingCharacters(in: .whitespaces), hasChip: activeStateFilter != nil,
                                 locationId: authManager.currentLocation?.id, facets: facets)) {
                let search = searchText.trimmingCharacters(in: .whitespaces)
                guard activeStateFilter != nil, !search.isEmpty else { await outside.load(nil); return }
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                await outside.load(ProductsScreen.query(locationId: authManager.currentLocation?.id, search: search,
                                                        filter: nil, facets: facets))
            }
            .task(id: listLoadKey) {
                if listLoadKey.query?.search != nil {
                    // Debounce typing: the next keystroke cancels this task during the sleep.
                    do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                }
                let key = listLoadKey
                // Back from a product. A tab change is a new key (`refreshTrigger`), so it does reload.
                if key == settledKey, let query = key.query, viewModel.keepsPlace(query) { return }
                await loadProducts()
                if !Task.isCancelled { settledKey = key }
            }
            .onChange(of: authManager.currentLocation?.id) {
                // Nothing from the previous store (or role) shows while this one loads.
                agingViewModel.reset()
                expiringViewModel.reset()
                startFacets.reset()
                facets = FacetSelection()
            }
            .task(id: authManager.currentLocation?.id) {
                await loadAgingData()
            }
            // Docked outside the List's own content (rather than as a Section row)
            // so it never inserts/removes a row — which was reflowing every row
            // below it and producing a visible jump each time cache warm-up
            // toggled on/off, e.g. right after popping back from ProductDetailView.
            .safeAreaInset(edge: .bottom) {
                if let dockStatus {
                    CatalogSyncDock(status: dockStatus, onRetry: viewModel.retrySync)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: dockStatus)
            .onChange(of: NetworkMonitor.shared.isConnected) { _, isConnected in
                if isConnected, viewModel.syncFailed { viewModel.retrySync() }
            }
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
        SkeletonCard(rows: 7, hasFigure: true, hasPhoto: true)
            .padding(DS.Space.gutterList)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
                .inkProminent()
            }
        }
    }
    
    // MARK: - Products List
    
    /// The rows on screen: Vencidos is the server's expiring list narrowed to products with an expired lot.
    private var listProducts: [Product] {
        guard activeFilter == .expired else { return viewModel.filteredProducts }
        let expired = ExpiredProducts.ids(lots: expiringViewModel.lots)
        return viewModel.filteredProducts.filter { expired.contains($0.id) }
    }

    @ViewBuilder private var productsSections: some View {
            if listProducts.isEmpty { outsideSection }
            // Products Section
            Section {
                if listProducts.isEmpty && (viewModel.isLoading || settledKey != listLoadKey) {
                    SkeletonCard(rows: 7, hasFigure: true, hasPhoto: true)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                } else if listProducts.isEmpty && viewModel.loadFailed {
                    // Not "no matches": this list didn't load.
                    AppEmptyStateView(
                        title: "No Disponible",
                        systemImage: "wifi.exclamationmark",
                        message: "No se pudo cargar esta lista. Desliza hacia abajo para reintentar."
                    )
                    .frame(minHeight: 240)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } else if listProducts.isEmpty {
                    noResultsCard
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(listProducts) { product in
                        Group {
                            if activeFilter == .archived {
                                archivedRow(product)
                            } else {
                                Button { openQuick(product, in: listProducts) } label: {
                                    boardRow(product)
                                }
                                .buttonStyle(.plain)
                                .listRowInsets(EdgeInsets())
                            }
                        }
                        .onAppear {
                            // Infinite scroll: trigger load-more when near the end
                            if product.id == listProducts.last?.id && viewModel.hasMore {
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
                if (activeFilter != nil && activeFilter != .all) || !searchText.isEmpty {
                    HStack {
                        if let activeFilter, activeFilter != .all {
                            Text("\(listProducts.count) \(activeFilter.rawValue)")
                        } else if !searchText.isEmpty {
                            Text("\(listProducts.count) resultados")
                        }
                        Spacer()
                    }
                }
            } footer: {
                // A state's list isn't the catalog: its own count is in the header, `totalCount` is the unfiltered one.
                if viewModel.totalCount > 0, activeStateFilter == nil {
                    Text("Mostrando \(viewModel.products.count) de \(viewModel.totalCount) productos")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if !listProducts.isEmpty { outsideSection }
    }

    @ViewBuilder private var outsideSection: some View {
        if let note = outsideNote {
            Section {
                Button { withAnimation { activeFilter = nil } } label: {
                    HStack {
                        Text(note).font(.subheadline)
                        Spacer()
                        Text("Ver").font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Color.ds.ink)
                    .frame(minHeight: DS.minTapSize)
                }
            }
        }
    }

    /// Nothing matches the search or the filters (board `Productos`). Not the empty catalog (`emptyStateView`) nor a
    /// list that didn't load.
    private var noResultsCard: some View {
        VStack(spacing: DS.Spacing.s) {
            Text(NoResults.title(search: searchText))
                .font(.headline)
                .foregroundStyle(Color.ds.ink)
            Text("Revisa la ortografía, busca por sustancia activa o escanea el código.")
                .font(.subheadline)
                .foregroundStyle(Color.ds.muted)
            HStack(spacing: DS.Spacing.s) {
                Button {
                    // Everything, the search included, as on the board: back to the start screen.
                    searchText = ""
                    activeFilter = nil
                    facets = FacetSelection()
                } label: {
                    noResultsButton("Quitar filtros", ink: Color.ds.ink, fill: Color.ds.paper)
                }
                if authManager.isOwner || authManager.isManager {
                    Button {
                        searchFocused = false
                        sheet = .newProduct
                    } label: {
                        noResultsButton("Dar de alta", ink: Color.ds.card, fill: Color.ds.ink)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.top, DS.Spacing.xs)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(DS.Space.s5)
        .dsCardBackground()
    }

    private func noResultsButton(_ title: String, ink: Color, fill: Color) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, DS.Spacing.m)
            .frame(minHeight: DS.minTapSize)
            .background(fill, in: .rect(cornerRadius: DS.Radius.card))
    }

    // MARK: - Start Screen
    // No search, no state: the products opened recently on this phone (from the cache, so it works
    // offline), the categories to explore, and Ver todo. No list request.

    @ViewBuilder private var homeSections: some View {
            Section {
                if viewModel.recents.isEmpty {
                    Text("Busca o escanea un producto. Los que abras aparecerán aquí.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ds.muted)
                } else {
                    ForEach(viewModel.recents) { product in
                        Button { openQuick(product, in: viewModel.recents) } label: {
                            boardRow(product)
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets())
                    }
                }
            } header: {
                SectionHeader("Recientes").listRowInsets(EdgeInsets())
            }

            categoriesSection
            verTodoRow
    }

    private var isHome: Bool { listLoadKey.query == nil }

    /// One List for the start screen and the results. Swapping two Lists tore down the scroll view and dropped the
    /// keyboard on the first character, so the sections change inside a single List instead.
    private var mainList: some View {
        ScrollViewReader { proxy in
        List {
            headerSection.id("top")
            if isHome { homeSections } else { productsSections }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(Color.ds.paper)
        // Another list in the same List: it starts at its top, not where the last one was.
        .onChange(of: activeFilter) { proxy.scrollTo("top", anchor: .top) }
        .onChange(of: facets) { proxy.scrollTo("top", anchor: .top) }
        // Vencidos narrows the server's expiring list on the phone, so it needs every page, not just the visible ones.
        .task(id: viewModel.filteredProducts.count) {
            if activeFilter == .expired, viewModel.hasMore { await viewModel.loadMoreProducts() }
        }
        // Coming back from a product: it's now the most recent.
        .onAppear { viewModel.refreshRecents() }
        .task(id: authManager.currentLocation?.id) {
            await startFacets.load(locationId: authManager.currentLocation?.id, search: "", filter: nil, selection: FacetSelection())
        }
        }
    }

    // MARK: - Board header: search, filters, active pills

    private var activeStateFilter: ProductFilter? {
        activeFilter.flatMap { $0 == .all ? nil : $0 }
    }

    /// With a search and a state on: how many matches the state hides (the second count comes from `outside`).
    private var outsideNote: String? {
        guard let state = activeStateFilter, let without = outside.matchesWithoutChip else { return nil }
        return OutsideChipNote.make(search: searchText, chipLabel: state.boardTitle,
                                    matchesWithoutChip: without, matchesWithChip: listProducts.count)
    }

    private struct OutsideKey: Hashable { let search: String; let hasChip: Bool; let locationId: String?; let facets: FacetSelection }

    private var activeFilterCount: Int {
        (activeStateFilter == nil ? 0 : 1) + (facets.categoryId == nil ? 0 : 1) + (facets.supplierId == nil ? 0 : 1) + facets.attributes.count
    }

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: DS.Space.s5) {
                ProductsSearchBar(text: $searchText, activeFilters: activeFilterCount, focus: $searchFocused) { showFilters = true }
                if activeFilter != nil || !facets.isEmpty {
                    activePills
                }
                if viewModel.counts.local > 0 {
                    localSyncRow
                }
            }
            .modifier(UnclippedRow())
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listSectionSeparator(.hidden)
        .modifier(WideSection())
    }

    private var activePills: some View {
        FlowLayout(spacing: DS.Space.s3) {
            if let state = activeStateFilter {
                ActiveFilterPill(title: state.boardTitle) { activeFilter = nil }
            } else if activeFilter == .all {
                ActiveFilterPill(title: "Todo el catálogo", showsDot: false) { activeFilter = nil }
            }
            if let id = facets.categoryId {
                ActiveFilterPill(title: startFacets.facets?.categories.first { $0.id == id }?.name ?? "Categoría",
                                 showsDot: false) { facets = FacetSelection(supplierId: facets.supplierId) }
            }
            if facets.supplierId != nil {
                ActiveFilterPill(title: "Proveedor", showsDot: false) { facets.supplierId = nil }
            }
            if listLoadKey.query?.isSortable == true { sortMenu }
            ForEach(facets.attributes, id: \.self) { attribute in
                ActiveFilterPill(title: attribute.value, showsDot: false) {
                    facets.toggleAttribute(key: attribute.key, value: attribute.value)
                }
            }
        }
    }

    /// Ver todo only: search and chip lists keep the server's order. Not in the bar, where a third button left no room
    /// for the title next to a long store name. Uses Picker to avoid SwiftUI Menu+ForEach first-item bug.
    private var sortMenu: some View {
        Menu {
            Picker("Ordenar por", selection: $sortOption) {
                ForEach(ProductSortOption.allCases, id: \.self) { Text(sortName($0)).tag($0) }
            }
        } label: {
            HStack(spacing: DS.Space.s3) {
                Image(systemName: "arrow.up.arrow.down").font(.caption.weight(.bold))
                Text(sortTitle).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.ds.ink)
            .padding(.horizontal, DS.Space.s5)
            .frame(minHeight: DS.minTapSize)
            .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.chip))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ordenar por: \(sortTitle)")
    }

    /// Never the name of an order the rows don't have.
    private var sortTitle: String { viewModel.sortIgnored ? "Sin ordenar" : sortName(sortOption) }

    private func sortName(_ option: ProductSortOption) -> String { listLoadKey.query?.title(for: option) ?? option.rawValue }

    private var categoriesSection: some View {
        Section {
            if let categories = startFacets.facets?.categories, !categories.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: DS.Space.s4), GridItem(.flexible())], spacing: DS.Space.s4) {
                    ForEach(categories) { category in
                        Button {
                            facets.selectCategory(category.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(category.name).font(.headline.weight(.medium)).foregroundStyle(Color.ds.ink)
                                Text("\(category.count) producto\(category.count == 1 ? "" : "s")")
                                    .font(.subheadline).foregroundStyle(Color.ds.muted)
                            }
                            .padding(.vertical, DS.Space.s4)
                            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                            .padding(.horizontal, DS.Space.s5)
                            .dsCardBackground()
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listRowInsets(EdgeInsets(top: DS.Space.s3, leading: 0, bottom: DS.Space.s3, trailing: 0))
                .listRowBackground(Color.clear)
            }
        } header: {
            if startFacets.facets?.categories.isEmpty == false { SectionHeader("Explorar por categoría").listRowInsets(EdgeInsets()) }
        }
    }

    private var verTodoRow: some View {
        Section {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { activeFilter = .all }
            } label: {
                let total = viewModel.counts.total
                HStack(spacing: DS.Space.s3) {
                    Text(total > 0 ? "Ver todo el catálogo · \(total.formatted())" : "Ver todo el catálogo")
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
            }
            .listRowBackground(Color.clear)
        }
    }

    /// A product as the board draws it. The headline and context lines show only once a state is chosen.
    private func boardRow(_ product: Product) -> some View {
        ProductBoardRow(
            product: product,
            canViewCosts: authManager.canViewCosts,
            lines: rowLines(for: product))
    }

    private func openQuick(_ product: Product, in list: [Product]) {
        searchFocused = false // the keyboard would cover the sheet
        quickList = list
        quickDetent = .quickOpen
        quickId = product.id
    }

    private func openProductAfterSheet() {
        guard let product = productAfterSheet else { return }
        productAfterSheet = nil
        fullProduct = product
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
            boardRow(product)
            Button("Desarchivar") {
                Task { await viewModel.unarchive(product) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    // MARK: - Catalog Warm-Up Banner

    /// Non-blocking: scanning still finds uncached products through the server's exact search.
    /// The download shows only after 1 s, so a quick one doesn't flash.
    private var dockStatus: CatalogSyncStatus? {
        let status = viewModel.syncStatus(isConnected: NetworkMonitor.shared.isConnected)
        return status?.kind == .syncing && !showSyncBanner ? nil : status
    }

    // MARK: - Filter Chips
    // Compact single-row chips — this is the only "attention" surface left in
    // the list body (each chip's badge count/color mirrors what a separate
    // attention banner used to spell out). Dashboard owns cross-tab alerting.

    /// nil while the chip's ids or counts are loading or failed to load (shown as "—").
    private func filterCount(for filter: ProductFilter) -> Int? {
        if filter != .atRisk && filter != .expiringSoon && filter != .expired && !viewModel.countsKnown { return nil }
        switch filter {
        case .all: return viewModel.totalCount
        case .lowStock: return viewModel.counts.lowStock
        case .outOfStock: return viewModel.counts.outOfStock
        case .inStock: return viewModel.counts.inStock
        case .atRisk: return agingViewModel.stalledCount.value
        case .expiringSoon: return riskSet(for: filter).count
        case .expired: return riskSet(for: filter).count == nil ? nil : ExpiredProducts.ids(lots: expiringViewModel.lots).count
        case .lowMargin: return viewModel.counts.lowMargin
        case .paused: return viewModel.counts.paused
        case .archived: return nil
        }
    }

    // MARK: - Stats Row
    // Replaces the old 3-column summary card. Sits right below the filter
    // chips (not the footer) so it's visible without scrolling past the
    // whole product list.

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
            await viewModel.loadHome(locationId: locationId, withCosts: authManager.canViewCosts)
        }
    }
    
    private func loadAgingData() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        // Independent loads — fire in parallel
        // En Riesgo (no sale in 90 days) is a cost view: cashiers neither get the chip nor the load.
        let canViewCosts = authManager.canViewCosts
        async let atRiskLoad: () = canViewCosts ? agingViewModel.loadStalledCount(locationId: locationId) : ()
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
        await viewModel.lookup(code: code, locationId: authManager.currentLocation?.id)
    }
}

// MARK: - Preview

#Preview {
    ProductsView()
        .environmentObject(AuthManager.shared)
}

// iOS 26 clips a List row to the section's big corners, which cut the search field and the pills. The section goes edge
// to edge and the content keeps the margin, clear of the curve. Not a section header instead: the keyboard closed on
// the first character. Before iOS 26 the corners are smaller than the field's own.
private struct WideSection: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content.listSectionMargins(.horizontal, 0) } else { content }
    }
}

private struct UnclippedRow: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content.padding(.horizontal, DS.Space.gutterList) } else { content }
    }
}
