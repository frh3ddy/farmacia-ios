import SwiftUI
import FarmaciaKit
import os

// MARK: - Product Detail View
// This is the unified product hub — catalog info, pricing, stock,
// inventory actions (receive/adjust), and recent activity in one place.

struct ProductDetailView: View {
    @EnvironmentObject var authManager: AuthManager
    @Environment(\.dismiss) var dismiss
    let product: Product
    var onProductUpdated: ((Product) -> Void)? = nil
    /// Archived from Editar: the list drops it (this screen then closes).
    var onProductArchived: ((String) -> Void)? = nil
    /// A product was merged into this one: its id leaves the list.
    var onProductMerged: ((String) -> Void)? = nil
    
    /// Every sheet this screen opens, on one `.sheet(item:)`: two can never
    /// compete for the same presentation host, and each carries its own data
    /// (with `.sheet(isPresented:)` the content was built before a Menu
    /// action's state landed — the adjustment sheet showed the wrong type).
    @State private var sheet: DetailSheet?
    @State private var showMovements = false
    @State private var currentProduct: Product?
    
    
    // Product-level activity data
    @StateObject private var activityViewModel = ProductActivityViewModel()
    
    // FIFO batch / valuation data
    @StateObject private var batchViewModel = ProductBatchViewModel()
    
    // Cost & Supplier history data (from SupplierProduct + SupplierCostHistory tables)
    @StateObject private var costSupplierViewModel = CostSupplierViewModel()
    
    // Shared inventory view model for forms
    @StateObject private var inventoryViewModel = InventoryViewModel()
    
    // Image upload state
    @State private var isUploadingImage = false
    @State private var uploadedImageUrl: String? = nil
    @State private var showImageUploadError = false
    @State private var showImageViewer = false
    /// Chosen in the viewer; started once the viewer has closed.
    @State private var photoSourceAfterViewer: PhotoSource?
    /// Camera/library → crop → preview (FarmaciaKit `PhotoFlow`, shared with
    /// Nuevo Producto); Listo uploads.
    @State private var photoFlow = PhotoFlow<UIImage>()
    @State private var pendingOriginalImage: UIImage?
    @State private var pendingLiftedImage: UIImage?
    @State private var pendingBackgroundRemoved = true
    @State private var isLiftingPhoto = false
    @State private var refreshErrorMessage: String?
    @State private var showRefreshError = false
    @State private var offlineQueue = OfflineQueueManager.shared
    @State private var storeStock: [StoreStock] = []
    @State private var storeStockLoaded = false
    /// Ajustes' "Margen bajo si ganan menos de" for this store.
    @State private var lowMarginPct = CostRiseWarning.defaultLowMarginPct
    /// Set by Editar's archive: the screen closes once the sheet is gone.
    @State private var wasArchived = false
    /// Editar producto, full screen.
    @State private var isEditing = false
    /// Recibir inventario opens full screen, like Editar (the board's Cancelar pill), not on the sheet.
    @State private var isReceiving = false
    @State private var mergeToast: String?
    /// Set by Editar's archive refusal ("Contar existencias"): the count opens once Editar is gone.
    @State private var countsAfterEdit = false

    private var canEditPrice: Bool {
        PriceEditing.canEdit(isOwner: authManager.isOwner, isManager: authManager.isManager, tracksInventory: displayProduct.tracksInventory)
    }

    private var displayProduct: Product {
        currentProduct ?? product
    }
    
    var body: some View { mainContent.compactProductText() }

    private var mainContent: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: DS.Spacing.m) {
                // Identity
                headerCard

                if let notice = ExpiryNotice.make(lots: batchViewModel.batches, canViewCosts: authManager.canViewCosts) {
                    expiryBanner(notice, showLots: { withAnimation { proxy.scrollTo("lotes", anchor: .top) } },
                                 primary: bannerAction(for: notice))
                }

                if displayProduct.tracksInventory != false {
                    ProductInventoryCard(
                        product: displayProduct,
                        locationName: authManager.currentLocation?.name,
                        currentLocationId: authManager.currentLocation?.id,
                        storeStock: storeStock,
                        storeStockLoaded: storeStockLoaded,
                        knownLocations: authManager.availableLocations.count,
                        expiredUnits: expiredUnits ?? 0
                    )
                }

                // Price, cost, margin and where the cost comes from
                ProductEconomicsBox(
                    product: displayProduct,
                    canViewCosts: authManager.canViewCosts,
                    isCostLoading: isCostLoading,
                    unitCost: unitCost,
                    supplierCount: costSupplierViewModel.suppliers.count,
                    onShowSuppliers: { sheet = .suppliers },
                    onEditCost: CostPencil.isVisible(isManagerOrOwner: authManager.isManager, tracksInventory: displayProduct.tracksInventory)
                        ? { showMovements = true } : nil,
                    onEditPrice: canEditPrice ? { sheet = .editPrice(suggested: nil) } : nil,
                    nextLotMargin: authManager.canViewCosts
                        ? NextLotMargin.make(price: displayProduct.sellingPrice, shownCost: unitCost?.cost, lots: batchViewModel.batches) : nil,
                    costWarning: costRiseWarning,
                    stalePrice: stalePrice
                )

                // FIFO lots
                lotsSection

                // Same rule as the server's: the others would only see an error.
                if authManager.canManageInventory {
                    ProductRecentActivitySection(
                        locationName: authManager.currentLocation?.name,
                        items: activityViewModel.combinedActivity,
                        isLoading: activityViewModel.isLoading,
                        message: activityViewModel.movements.message(.all)
                    ) { activityFullView(tab: .all) }
                }

                ProductDetailsCard(product: displayProduct, role: authManager.currentEmployee?.role)

                pauseRow
            }
            .padding(.horizontal, DS.Space.gutterDetail)
            // The bar already leaves room under its buttons: with it, the same gap as between cards.
            .padding(.top, DS.Space.s1)
            .padding(.bottom, DS.Spacing.m)
        }
        }
        .background(Color.ds.paper)
        .safeAreaInset(edge: .bottom) {
            actionBar
        }
        .overlay(alignment: .bottom) { ToastBanner(text: mergeToast) { mergeToast = nil } }
        .animation(.easeInOut(duration: 0.25), value: mergeToast)
        .navigationDestination(isPresented: $showMovements) { activityFullView(tab: .receivings) }
        .navigationTitle("Producto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Editar producto is the owner's (S38); other roles keep Editar precio.
            if authManager.isOwner {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Editar", systemImage: "pencil") {
                        isEditing = true
                    }
                    // The list row lacks the description and medication link; the form starts from the full product.
                    .disabled(currentProduct == nil)
                }
            } else if canEditPrice {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Editar precio", systemImage: "pencil") {
                        sheet = .editPrice(suggested: nil)
                    }
                }
            }
        }
        // Full screen like Nuevo producto (the board's Cancelar pill); after it, as after a sheet.
        .fullScreenCover(isPresented: $isEditing, onDismiss: afterPresentation) {
                EditProductView(product: displayProduct) { change in
                    switch change {
                    case .saved:
                        Task { await refreshProduct() }
                    case .updated(let updated):
                        applyPauseChange(updated)
                        Task { await refreshProduct() }
                    case .archived:
                        ProductCacheManager.shared.deleteProduct(id: product.id)
                        wasArchived = true
                    case .merged(let mergedId, let units):
                        ProductCacheManager.shared.deleteProduct(id: mergedId)
                        onProductMerged?(mergedId)
                        showMergeToast(MergeSummary.toast(units: units))
                        // The merge moved lots, receivings, adjustments, sales and suppliers here.
                        Task { await refreshDependentData() }
                        Task { await refreshProduct() }
                    case .countStock:
                        countsAfterEdit = true
                    }
                }
        }
        .fullScreenCover(isPresented: $isReceiving, onDismiss: afterPresentation) {
            ReceiveInventoryFormView(
                viewModel: inventoryViewModel,
                product: displayProduct,
                onComplete: { _ in
                    Task { await refreshDependentData() }
                }
            )
        }
        .sheet(item: $sheet, onDismiss: afterPresentation) { sheet in
            switch sheet {
            case .editPrice(let suggested):
                EditPriceView(product: displayProduct, onUpdate: { updatedProduct in
                    currentProduct = updatedProduct
                    // Propagate the new price to the products list + SwiftData cache
                    onProductUpdated?(updatedProduct)
                    // Follow with a fresh GET — the server is the source of truth
                    // and the PATCH response may not carry every derived field
                    Task {
                        await refreshProduct()
                    }
                }, suggestedPrice: suggested, cost: unitCost?.cost, costDate: unitCostDate)
            case .adjust(let type):
                AdjustmentFormView(
                    adjustmentType: type,
                    viewModel: inventoryViewModel,
                    product: displayProduct,
                    onComplete: {
                        Task { await refreshDependentData() }
                    },
                    expiredUnits: expiredUnits,
                    canAddStock: canAddStock
                )
            case .pause:
                PauseProductView(product: displayProduct) { applyPauseChange($0) }
            case .expiry(let batch):
                LotExpirySheet(batch: batch) {
                    Task { await refreshDependentData() }
                }
            case .batch(let batchId):
                BatchDetailView(batchId: batchId, productName: displayProduct.displayName)
            case .fixCost(let receiving):
                FixReceivingCostView(receiving: receiving, price: displayProduct.sellingPrice) { cost in
                    await fixReceivingCost(receiving, cost)
                }
            case .suppliers:
                CostSupplierSheet(
                    productId: displayProduct.id,
                    productName: displayProduct.displayName,
                    price: displayProduct.sellingPrice,
                    lowMarginPct: lowMarginPct,
                    viewModel: costSupplierViewModel,
                    canEdit: authManager.isManager,
                    allSuppliers: $inventoryViewModel.suppliers,
                    loadAllSuppliers: { await inventoryViewModel.loadSuppliers() },
                    reload: loadCostSupplierData,
                    onDone: { self.sheet = nil }
                )
            }
        }
        .task {
            RecentProductsStore.record(product.id) // Productos' start screen
            // All three loads are independent — fire in parallel.
            // Suppliers are fetched here so the receive sheet doesn't need to re-fetch.
            async let productRefresh: () = refreshProduct()
            async let suppliersLoad: () = inventoryViewModel.loadSuppliers()
            async let costSupplierLoad: () = loadCostSupplierData()
            async let storeStockLoad: () = loadStoreStock()
            _ = await (productRefresh, suppliersLoad, costSupplierLoad, storeStockLoad)
        }
        .task(id: "fifo-batches") {
            // Lazy: load FIFO batches only for owners/managers
            if authManager.isOwner || authManager.isManager {
                await loadBatchData()
            }
        }
        .task(id: "activity") {
            // Lazy: load activity history after main data
            await loadActivity()
        }
        .pullToRefresh {
            await refreshDependentData()
        }
        .onChange(of: offlineQueue.pendingCount) { oldValue, newValue in
            // A queued write for this product may have just synced (or been
            // moved to failedRequests) — re-fetch so the screen can't keep
            // showing pre-edit numbers after the edit actually landed.
            if newValue < oldValue {
                Task { await refreshDependentData() }
            }
        }
        .alert("Square", isPresented: $inventoryViewModel.showsSquareWarning) {
            Button("OK") {}
        } message: {
            Text(inventoryViewModel.squareWarning ?? "")
        }
        .alert("Éxito", isPresented: $inventoryViewModel.showSuccess) {
            Button("OK") {}
        } message: {
            Text(inventoryViewModel.successMessage ?? "Operación completada")
        }
        .alert("Error al Subir Imagen", isPresented: $showImageUploadError) {
            Button("OK") {}
        } message: {
            Text("No se pudo subir la imagen del producto. Intenta de nuevo.")
        }
        .alert("Error al Actualizar", isPresented: $showRefreshError) {
            Button("OK") {}
        } message: {
            Text(refreshErrorMessage ?? "No se pudieron cargar los datos más recientes del producto.")
        }
    }
    
    // MARK: - Header (identity + economics)

    private static let photoSize: CGFloat = 64

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(alignment: .top, spacing: DS.Spacing.m) {
                productPhoto

                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    // Never truncated: pharmacy names run long (strength, form, count);
                    // the card grows instead.
                    let tags = displayProduct.rowTags
                    Text(tags?.title ?? displayProduct.displayName)
                        .font(.title3)
                        .bold()
                        .fixedSize(horizontal: false, vertical: true)
                    if let tags, !tags.tags.isEmpty { ProductTagChips(tags: tags.tags) }
                    codesLine
                    if let here = displayProduct.totalInventory, here <= 0, displayProduct.tracksInventory != false,
                       (displayProduct.boxesAvailable ?? 0) <= 0 {
                        ToneBadge("Agotado", tone: .critical)
                    }
                }

                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// Owners and managers, and not while a photo is on its way.
    private var canChangePhoto: Bool {
        (authManager.isOwner || authManager.isManager) && !isUploadingImage && !isLiftingPhoto
    }

    private var productPhoto: some View {
        ZStack {
            // Tapping opens the full-screen viewer, where the photo is changed. A Button, so VoiceOver can reach
            // it; the viewer's cover sits here, apart from the photo flow's.
            if let displayUrl = uploadedImageUrl ?? displayProduct.squareImageUrl {
                Button {
                    showImageViewer = true
                } label: {
                    CachedProductImage(url: displayUrl, targetSize: CGSize(width: Self.photoSize, height: Self.photoSize)) {
                        productPlaceholder
                    }
                    .frame(width: Self.photoSize, height: Self.photoSize)
                    .clipShape(.rect(cornerRadius: DS.Radius.l))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ver foto del producto")
                .fullScreenCover(isPresented: $showImageViewer, onDismiss: {
                    guard let source = photoSourceAfterViewer else { return }
                    photoSourceAfterViewer = nil
                    photoFlow.start(source)
                }) {
                    ProductImageViewer(
                        imageUrl: displayUrl,
                        productName: displayProduct.displayName,
                        onChangePhoto: canChangePhoto ? { photoSourceAfterViewer = $0 } : nil
                    )
                }
            } else if canChangePhoto {
                // Nothing to view yet: the empty photo itself adds one.
                Menu {
                    PhotoSourceButtons { photoFlow.start($0) }
                } label: {
                    productPlaceholder
                }
                .accessibilityLabel("Agregar foto")
            } else {
                productPlaceholder
            }

            if isUploadingImage {
                ProgressView()
                    .frame(width: Self.photoSize, height: Self.photoSize)
                    .background(Color.black.opacity(0.3))
                    .clipShape(.rect(cornerRadius: DS.Radius.l))
            }
        }
        .productPhotoFlow($photoFlow, onCropped: photoCropped) {
            if let stagedImage = pendingOriginalImage {
                ProductPhotoPreviewView(
                    liftedImage: pendingLiftedImage,
                    originalImage: stagedImage,
                    backgroundRemoved: $pendingBackgroundRemoved,
                    isLifting: isLiftingPhoto,
                    onRetake: { photoFlow.retake() },
                    onDone: {
                        let finalImage = pendingBackgroundRemoved
                            ? (pendingLiftedImage ?? stagedImage)
                            : stagedImage
                        photoFlow.cancel()
                        pendingOriginalImage = nil
                        pendingLiftedImage = nil
                        Task {
                            await uploadProductImage(finalImage)
                        }
                    }
                )
            }
        }
    }

    /// Laboratory · barcode · SKU (board Main): the laboratory in the text font, the codes monospaced to scan by eye.
    @ViewBuilder
    private var codesLine: some View {
        let sku = displayProduct.sku.flatMap { $0.isEmpty ? nil : $0 }
        let gtin = displayProduct.gtin.flatMap { $0.isEmpty ? nil : $0 }
        let lab = displayProduct.laboratory?.name
        let codes = [gtin, sku.map { "SKU \($0)" }].compactMap { $0 }.joined(separator: " · ")
        if lab != nil || !codes.isEmpty {
            // One text, so a long laboratory wraps instead of squeezing the codes.
            (Text(lab ?? "") + Text(lab != nil && !codes.isEmpty ? " · " : "") + Text(codes).monospaced())
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel([lab.map { "Laboratorio \($0)" }, gtin.map { "Código de barras \($0)" }, sku.map { "SKU \($0)" }]
                    .compactMap { $0 }.joined(separator: ", "))
        }
    }

    private var productPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DS.Radius.l)
                .fill(.fill.tertiary)
                .frame(width: Self.photoSize, height: Self.photoSize)

            Image(systemName: canChangePhoto ? "camera" : "shippingbox.fill")
                .font(.title2)
                .foregroundStyle(Color.ds.muted)
        }
    }

    // MARK: - Economics

    /// The one cost this screen shows, and its margin uses: the latest supplier
    /// cost (preferred, else first), or the average cost without a supplier.
    /// "El costo subió con la compra del 16 dic · margen bajo (menos de 20%)": the shown supplier's last purchase cost more
    /// than the one before, and the margin is under the threshold (`CostRiseWarning`).
    /// The banner's one action, as the board has it: Promoción while the lot is still sellable (for who may edit the
    /// price, with a price to suggest), Registrar merma once it expired (the Vencido adjustment).
    private func bannerAction(for notice: ExpiryNotice) -> (title: String, run: () -> Void)? {
        if notice.tone == .critical {
            return ("Registrar merma", { sheet = .adjust(.expired) })
        }
        guard canEditPrice,
              let price = PromotionPrice.suggested(price: displayProduct.sellingPrice,
                                                   cost: authManager.canViewCosts ? unitCost?.cost : nil)
        else { return nil }
        return ("Promoción", { sheet = .editPrice(suggested: price) })
    }

    private func expiryBanner(_ notice: ExpiryNotice, showLots: @escaping () -> Void,
                              primary: (title: String, run: () -> Void)?) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(notice.tone.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(notice.title).font(.subheadline.weight(.semibold))
                    Text(notice.subtitle).font(.caption).foregroundStyle(Color.ds.muted).monospacedDigit()
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            // Under the text, which gets the whole width; one over the other when large text doesn't fit.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Space.s4) { bannerButtons(showLots: showLots, primary: primary) }
                VStack(spacing: DS.Space.s4) { bannerButtons(showLots: showLots, primary: primary) }
            }
        }
        .padding(DS.Spacing.m)
        .background(notice.tone.color.opacity(0.1), in: .rect(cornerRadius: DS.Radius.card))
    }

    @ViewBuilder private func bannerButtons(showLots: @escaping () -> Void,
                                            primary: (title: String, run: () -> Void)?) -> some View {
        if let primary { bannerButton(primary.title, action: primary.run) }
        bannerButton("Ver lotes", action: showLots)
    }

    private func bannerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
                .padding(.horizontal, DS.Space.s4)
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.ctl))
        }
        .buttonStyle(.plain)
    }

    private var costRiseWarning: String? {
        guard authManager.canViewCosts, let unitCost, case .supplier(_, let last) = unitCost.source,
              let previous = unitCost.previousCost,
              CostRiseWarning.isActive(price: displayProduct.sellingPrice, cost: unitCost.cost, previousCost: previous,
                                       lowMarginPct: lowMarginPct)
        else { return nil }
        let when = last.map { " con la compra del \(DisplayDate.shortDay($0))" } ?? ""
        return "El costo subió\(when) · margen bajo (menos de \(Int(lowMarginPct))%)"
    }

    /// "Mismo precio desde ene 2026 · el costo subió 25% desde entonces" (`StalePrice`).
    private var stalePrice: String? {
        guard authManager.canViewCosts else { return nil }
        let costs = costSupplierViewModel.costHistory.flatMap(\.costHistory).map(\.record).filter(\.isPaid).map { (cost: $0.cost, date: $0.date) }
        return StalePrice.text(since: displayProduct.priceSince, cost: unitCost?.cost, costs: costs, hasCostWarning: costRiseWarning != nil)
    }

    private var unitCost: UnitCost? {
        // Without the history a supplier's price could be a quote: the stock's average is at least what was paid.
        guard costSupplierViewModel.hasHistory else { return UnitCost.pick(suppliers: [], averageCost: displayProduct.averageCost) }
        let listed = costSupplierViewModel.suppliers, history = costSupplierViewModel.costHistory
        func records(_ group: SupplierCostHistoryGroup?) -> [UnitCost.Record] { (group?.costHistory ?? []).map(\.record) }
        return UnitCost.pick(
            suppliers: listed.map { supplier in
                UnitCost.Supplier(id: supplier.id, name: supplier.name, cost: supplier.costDouble, isPreferred: supplier.isPreferred,
                                  records: records(history.first { $0.supplierId == supplier.id }))
            } + history.filter { group in !listed.contains { $0.id == group.supplierId } }.map {
                UnitCost.Supplier(id: $0.supplierId, name: $0.supplierName, cost: 0, isPreferred: false, isListed: false, records: records($0))
            },
            averageCost: displayProduct.averageCost
        )
    }

    /// Suppliers or their history still loading: a placeholder instead of a cost that then changes.
    private var isCostLoading: Bool {
        costSupplierViewModel.isLoading && (costSupplierViewModel.suppliers.isEmpty || !costSupplierViewModel.hasHistory)
    }

    // MARK: - Inventory

    /// A lot's Corregir costo: its receiving's sheet, or Recepciones when the lot isn't in the loaded list
    /// (a piece split from another lot, or older than the newest 100).
    private func correctCost(of batch: BatchValuation) {
        if let receiving = activityViewModel.receivings.first(where: { $0.inventoryBatchId == batch.batchId }) {
            sheet = .fixCost(receiving)
        } else {
            showMovements = true
        }
    }

    private func activityFullView(tab: MovementList.Tab) -> some View {
        ProductActivityFullView(
            product: displayProduct,
            activity: activityViewModel,
            storeName: authManager.currentLocation.map { StoreShortName.of($0.name) },
            canViewCosts: authManager.canViewCosts,
            reload: { await loadActivity() },
            retryReceiving: canRetrySync ? { receiving in
                await retrySync(.retrySquareSync(receivingId: receiving.id))
            } : nil,
            retryAdjustment: canRetrySync ? { adjustment in
                await retrySync(.retryAdjustmentSquareSync(adjustmentId: adjustment.id))
            } : nil,
            fixReceivingCost: ReceivingCostFix.canFix(isOwner: authManager.isOwner) ? { receiving, cost in
                await fixReceivingCost(receiving, cost)
            } : nil,
            tab: tab
        )
    }

    // MARK: - Action Bar

    /// Ajustar + Recibir inventario, pinned at the bottom (both ≥ 44pt).
    @ViewBuilder
    private var actionBar: some View {
        if authManager.canManageInventory {
            VStack(spacing: DS.Spacing.s) {
                if let name = authManager.currentLocation?.name {
                    HStack(spacing: DS.Spacing.xs) {
                        Image(systemName: "mappin.and.ellipse")
                        Text("En \(Text(name).bold())")
                        Spacer(minLength: 0)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.muted)
                    .padding(DS.Spacing.s)
                    .background(Color.ds.paper, in: .rect(cornerRadius: DS.Radius.card))
                    .accessibilityElement(children: .combine)
                }
                if !canAddStock {
                    Label("Este producto se vende solo en otra tienda", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                HStack(spacing: DS.Spacing.m) {
                    Button { selectAdjustment(.expired) } label: {
                        Label("Ajustar", systemImage: "slider.horizontal.3")
                            .foregroundStyle(Color.ds.ink)
                            .padding(.horizontal, DS.Space.s5)
                            .frame(minHeight: 50)
                            .dsCardBackground(radius: DS.Radius.card)
                    }
                    .buttonStyle(.plain)

                    if canAddStock {
                        Button {
                            isReceiving = true
                        } label: {
                            Label("Recibir inventario", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.ds.ink)
                        .foregroundStyle(Color.ds.card)
                    }
                }
                .controlSize(.large)
                .buttonBorderShape(.roundedRectangle(radius: DS.Radius.card))
                .fontWeight(.semibold)
            }
            .padding(.horizontal)
            .padding(.vertical, DS.Spacing.s)
            .background(Color.ds.card)
        }
    }
    
    
    @ViewBuilder
    private var lotsSection: some View {
        if authManager.isOwner || authManager.isManager {
            ProductLotsSection(
                batches: batchViewModel.batches,
                isLoading: batchViewModel.isLoading,
                hasFailed: batchViewModel.hasFailed,
                onSelectBatch: { sheet = .batch($0) },
                onEditExpiry: { sheet = .expiry($0) },
                onCorrectCost: ReceivingCostFix.canFix(isOwner: authManager.isOwner) ? { correctCost(of: $0) } : nil,
                onShrinkage: shrinkageAction
            )
            .id("lotes")
        }

        // Recent Activity (product-scoped)
    }

    private var unitCostDate: Date? {
        if case .supplier(_, let last) = unitCost?.source { return last }
        return nil
    }

    private var shrinkageAction: ((BatchValuation) -> Void)? {
        guard authManager.canManageInventory else { return nil }
        return { batch in
            let expired = batch.expiryDate.map { Expiry.isExpired($0) } ?? false
            selectAdjustment(expired ? .expired : .damage)
        }
    }

    /// Units in expired lots (from the start of their day, as in Alertas); nil when no lot has one, so Ajustar doesn't claim "0 vencidas".
    private var expiredUnits: Int? {
        let dated = batchViewModel.batches.filter { $0.expiryDate != nil }
        guard !dated.isEmpty else { return nil }
        return dated.filter { Expiry.isExpired($0.expiryDate!) }.reduce(0) { $0 + $1.quantity }
    }

    /// Pausar / Reanudar: was in the Ajustar menu, which is now the sheet.
    @ViewBuilder private var pauseRow: some View {
        switch pauseAction {
        case .pause:
            Button("Pausar producto", systemImage: "pause.circle") { sheet = .pause }
                .frame(minHeight: DS.minTapSize)
        case .resume:
            Button("Reanudar producto", systemImage: "play.circle") { Task { await resume() } }
                .frame(minHeight: DS.minTapSize)
        case nil:
            EmptyView()
        }
    }

    private func selectAdjustment(_ type: AdjustmentType) {
        sheet = .adjust(type)
    }

    // MARK: - Pause (stock alerts O5)

    private var pauseAction: PauseForm.Action? {
        PauseForm.action(alert: displayProduct.stockAlert, isManager: authManager.isManager,
                         tracksInventory: displayProduct.tracksInventory,
                         soldOnlyAtLocationId: displayProduct.soldOnlyAtLocationId,
                         currentLocationId: authManager.currentLocation?.id)
    }

    /// The API answers the updated row (stockAlert included): no refetch. Editar's
    /// price change doesn't come here: the price endpoint's row lacks the medication
    /// and attributes Editar loads from, so Editar sends `.saved` (a full re-fetch).
    private func applyPauseChange(_ updated: Product) {
        currentProduct = updated
        onProductUpdated?(updated)
        ProductCacheManager.shared.saveProduct(updated, from: authManager.currentLocation?.id)
    }

    private func resume() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        do {
            let response: ProductDetailResponse = try await APIClient.shared.request(
                endpoint: .resumeProduct(id: product.id), queryParams: ["locationId": locationId])
            if locationId == authManager.currentLocation?.id { applyPauseChange(response.data) }
        } catch NetworkError.cancelled {
        } catch {
            refreshErrorMessage = (error as? NetworkError)?.errorDescription ?? "No se pudo reanudar el producto."
            showRefreshError = true
        }
    }
    
    // MARK: - Actions

    /// Product detail + everything derived from it (activity, FIFO batches,
    /// cost/supplier history) — the bundle every write on this screen needs
    /// refreshed afterward, whether that write just completed live or was a
    /// queued offline edit that synced since the screen last loaded.
    private func refreshDependentData() async {
        async let productRefresh: () = refreshProduct()
        async let activityLoad: () = loadActivity()
        async let batchLoad: () = loadBatchData()
        async let costSupplierLoad: () = loadCostSupplierData()
        async let storeStockLoad: () = loadStoreStock()
        _ = await (productRefresh, activityLoad, batchLoad, costSupplierLoad, storeStockLoad)
    }

    private var expectsStoreStock: Bool {
        StoreStock.isExpected(tracksInventory: displayProduct.tracksInventory,
                              soldOnlyAtLocationId: displayProduct.soldOnlyAtLocationId)
    }

    private func loadStoreStock() async {
        guard expectsStoreStock else { return }
        let fresh = await APIClient.shared.storeStock(productId: product.id)
        // Empty is also what a failed request gives: keep the rows already on screen.
        if !fresh.isEmpty { storeStock = fresh }
        storeStockLoaded = true
    }

    private func showMergeToast(_ text: String) {
        mergeToast = text
        Task {
            try? await Task.sleep(for: .seconds(5))
            if mergeToast == text { mergeToast = nil }
        }
    }

    /// Drop the row only once Editar (or a sheet) is gone: removing it earlier pops this detail from under it.
    private func afterPresentation() {
        if wasArchived {
            onProductArchived?(product.id)
            dismiss()
        } else if countsAfterEdit {
            countsAfterEdit = false
            selectAdjustment(.countCorrection)
        }
    }

    private func refreshProduct() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        do {
            let response: ProductDetailResponse = try await APIClient.shared.request(
                endpoint: .getProduct(id: product.id),
                queryParams: ["locationId": locationId]
            )
            // Switched store meanwhile: this is the other one's stock and price.
            if locationId == authManager.currentLocation?.id {
                currentProduct = response.data
                onProductUpdated?(response.data)
                // Write-through: update cache with fresh product data
                ProductCacheManager.shared.saveProduct(response.data, from: locationId)
            }
        } catch NetworkError.cancelled {
            // A newer refresh (or the view going away) superseded this one —
            // not a real failure, nothing to show the user.
        } catch let error as NetworkError {
            refreshErrorMessage = error.errorDescription
            showRefreshError = true
        } catch {
            refreshErrorMessage = "No se pudieron cargar los datos más recientes del producto."
            showRefreshError = true
        }
    }
    
    private func loadActivity() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        if authManager.canManageInventory { await activityViewModel.loadActivity(productId: displayProduct.id, locationId: locationId) }
    }

    /// Receiving and found/return adjustments only where the product is sold (the API refuses the rest).
    private var canAddStock: Bool {
        StockEntry.canAdd(soldOnlyAtLocationId: displayProduct.soldOnlyAtLocationId,
                          currentLocationId: authManager.currentLocation?.id)
    }

    private var canRetrySync: Bool {
        SquareSync.canRetry(isOwner: authManager.isOwner)
    }

    /// Retries one record's Square sync, then reloads the activity so its warning clears.
    private func retrySync(_ endpoint: APIEndpoint) async -> String {
        let message = await SquareSyncRetry.run(endpoint).message
        await loadActivity()
        return message
    }
    
    /// Corregir costo; on success reloads what the new cost changes (history, supplier cost, lots).
    private func fixReceivingCost(_ receiving: InventoryReceiving, _ cost: Decimal) async -> String? {
        do {
            try await APIClient.shared.requestVoid(endpoint: .fixReceivingCost(receivingId: receiving.id),
                                                   body: ReceivingCostFix.Request(unitCost: cost))
        } catch {
            guard case .failed(let message) = SaveOutcome(error: error, fallback: ReceivingCostFix.failure) else {
                return ReceivingCostFix.failure
            }
            return message
        }
        async let activity: Void = loadActivity()
        async let suppliers: Void = loadCostSupplierData()
        async let batches: Void = loadBatchData()
        _ = await (activity, suppliers, batches)
        return nil
    }

    private func loadCostSupplierData() async {
        // Every caller (first load, refresh after a write) goes through here: the API refuses cashiers
        guard authManager.canViewCosts else { return }
        async let limit: () = loadLowMarginPct()
        await costSupplierViewModel.loadData(productId: displayProduct.id)
        await limit
    }

    private func loadLowMarginPct() async {
        guard authManager.isOwner || authManager.isManager, let store = authManager.currentLocation?.id,
              let rules: ReportResponse<StockRules> = try? await APIClient.shared.request(endpoint: .stockRules, queryParams: ["locationId": store])
        else { return }
        lowMarginPct = Double(rules.data[.lowMarginPct])
    }
    
    private func loadBatchData() async {
        // Same rule as the section: owners and managers (refresh after a write called it for everyone)
        guard authManager.isOwner || authManager.isManager,
              let locationId = authManager.currentLocation?.id else { return }
        await batchViewModel.loadBatches(
            productId: displayProduct.id,
            locationId: locationId
        )
    }
    
    /// The square photo, as the flow moves on to the preview: background
    /// removal runs while it's on screen (the preview shows a spinner), and
    /// Listo uploads the chosen version.
    private func photoCropped(_ image: UIImage) {
        pendingOriginalImage = image
        pendingLiftedImage = nil
        pendingBackgroundRemoved = true
        Task {
            isLiftingPhoto = true
            let lifted = await SubjectLifter.liftSubject(from: image)
            // Reference-identical result means lifting had no effect (no
            // clear subject, or it failed) — leave the toggle hidden.
            if lifted !== image {
                pendingLiftedImage = lifted
            }
            isLiftingPhoto = false
        }
    }

    private func uploadProductImage(_ image: UIImage) async {
        // Resize to upload ceiling (1600px longest edge) + compress to JPEG.
        // Camera photos are 12+ MP — uploading them raw produces multi-MB payloads.
        guard let imageData = image.jpegDataForUpload() else { return }
        
        isUploadingImage = true
        defer { isUploadingImage = false }
        
        do {
            let response: ImageUploadResponse = try await APIClient.shared.uploadImage(
                endpoint: .uploadProductImage(id: displayProduct.id),
                imageData: imageData,
                filename: "product_\(displayProduct.id).jpg"
            )
            if let url = response.imageUrl {
                // Invalidate caches so the fresh image is fetched even if
                // the backend reused the same URL
                if let oldUrl = URL(string: uploadedImageUrl ?? displayProduct.squareImageUrl ?? "") {
                    URLCache.shared.removeCachedResponse(for: URLRequest(url: oldUrl))
                }
                if let newUrl = URL(string: url) {
                    URLCache.shared.removeCachedResponse(for: URLRequest(url: newUrl))
                }
                ProductImageCache.shared.invalidate(url: url)
                uploadedImageUrl = url
                // Pull the fresh product (with the new image URL) and
                // propagate it to the products list + SwiftData cache
                // via onProductUpdated inside refreshProduct()
                await refreshProduct()
            }
        } catch {
            Logger.app.error("Failed to upload product image: \(error)")
            showImageUploadError = true
        }
    }
    
    
}

// MARK: - Product Detail Response

struct ProductDetailResponse: Decodable {
    let success: Bool
    let data: Product
}


// MARK: - Preview

#Preview {
    NavigationStack {
        ProductDetailView(product: Product(
            id: "1",
            name: "Paracetamol 500mg",
            sku: "PARA-500",
            categoryId: nil,
            squareProductName: "Paracetamol 500mg",
            squareDescription: "Pain reliever and fever reducer",
            squareImageUrl: nil,
            squareVariationName: "Regular",
            squareDataSyncedAt: Date(),
            category: nil,
            supplierCount: 2,
            createdAt: Date(),
            sellingPrice: 45.00,
            currency: "MXN",
            totalInventory: 150,
            averageCost: 30.00,
            hasSquareSync: true,
            tracksInventory: true
        ))
        .environmentObject(AuthManager.shared)
    }
}

// MARK: - Detail Sheet

/// What `ProductDetailView`'s single sheet shows.
private enum DetailSheet: Identifiable {
    /// `suggested`: Promoción starts the price field on it.
    case editPrice(suggested: Double?)
    case adjust(AdjustmentType)
    case batch(String)
    case expiry(BatchValuation)
    case fixCost(InventoryReceiving)
    case suppliers
    case pause

    var id: String {
        switch self {
        case .editPrice: "editPrice"
        case .adjust(let type): "adjust-\(type.id)"
        case .batch(let batchId): "batch-\(batchId)"
        case .expiry(let batch): "expiry-\(batch.batchId)"
        case .fixCost(let receiving): "fixCost-\(receiving.id)"
        case .suppliers: "suppliers"
        case .pause: "pause"
        }
    }
}
