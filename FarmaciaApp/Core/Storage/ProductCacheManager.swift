import Foundation
import FarmaciaKit
import SwiftData

// MARK: - ProductCacheManager
/// Manages SwiftData read/write for cached products.
/// All operations are synchronous on the caller's context (MainActor for UI reads).
/// NO business logic here — just CRUD on the cache.

///
/// One SwiftData store per pharmacy store, each in its own folder (`ProductCacheFolders`): reads only
/// ever see the store that is open, and switching back finds its rows and sync cursor as they were.

@MainActor
final class ProductCacheManager {
    static let shared = ProductCacheManager(root: .applicationSupportDirectory.appending(path: "ProductCache"))

    private let root: URL
    /// Kept alive next to its context.
    private var modelContainer: ModelContainer?
    private var modelContext: ModelContext? { didSet { modelContainer = modelContext?.container } }
    /// The store whose cache is open.
    private var locationId: String?

    init(root: URL) { self.root = root }

    /// Before the per-store folders the rows lived in the app's main store, next to the offline queue
    /// (which stays there). They are never read again: free the space.
    static func eraseLegacyRows(in container: ModelContainer) {
        let context = ModelContext(container)
        guard (try? context.fetchCount(FetchDescriptor<SyncMetadata>())) ?? 0 > 0 else { return }
        try? context.delete(model: CachedProduct.self)
        try? context.delete(model: SyncMetadata.self)
        try? context.save()
    }

    // MARK: - Scope

    private static let scopeKey = "products_scope"

    /// Call on every login and store switch, before anything reads the cache: opens this store's
    /// rows. A role change at the same store keeps them (no cost is cached). Rows saved in an
    /// older format are dropped. See ProductCacheScope.
    func prepare(for scope: ProductCacheScope) {
        if locationId != scope.locationId || modelContext == nil {
            modelContext = nil // never another store's rows, even if this one can't open
            locationId = scope.locationId
            let folder = root.appending(path: ProductCacheFolders.name(locationId: scope.locationId))
            // A damaged file is only a copy: start it over. If that fails too (disk full) the app
            // runs without a cache: lists and the scanner ask the server.
            modelContext = Self.open(folder) ?? {
                try? FileManager.default.removeItem(at: folder)
                return Self.open(folder)
            }()
            eraseUnusedFolders(opening: folder.lastPathComponent)
        }
        guard let context = modelContext, scope.needsClear(storedKey: storedValue(Self.scopeKey)) else { return }
        clearRows() // also drops the stored scope
        context.insert(SyncMetadata(key: Self.scopeKey, value: scope.key))
        try? context.save()
    }

    private static func open(_ folder: URL) -> ModelContext? {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let schema = Schema([CachedProduct.self, SyncMetadata.self])
            let config = ModelConfiguration(schema: schema, url: folder.appending(path: "products.store"))
            let context = ModelContext(try ModelContainer(for: schema, configurations: config))
            // Autosave off: we save explicitly after batch writes (avoids double writes)
            context.autosaveEnabled = false
            _ = try context.fetchCount(FetchDescriptor<SyncMetadata>())
            return context
        } catch {
            print("Failed to open product cache: \(error)")
            return nil
        }
    }

    /// A folder's date is when its store was last opened.
    private func eraseUnusedFolders(opening: String) {
        let files = FileManager.default
        try? files.setAttributes([.modificationDate: Date()], ofItemAtPath: root.appending(path: opening).path)
        let folders = (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let lastUsed = Dictionary(folders.compactMap { url in
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate).map { (url.lastPathComponent, $0) }
        }) { a, _ in a }
        for name in ProductCacheFolders.toErase(lastUsed: lastUsed, opening: opening, now: Date()) {
            try? files.removeItem(at: root.appending(path: name))
        }
    }

    /// Whether a response from `locationId` may be written: one that lands after a store switch
    /// carries the previous store's stock and price. Its own cache gets the change with its next sync.
    private func accepts(_ locationId: String?) -> Bool {
        locationId != nil && locationId == self.locationId
    }

    // MARK: - Read Operations
    
    /// Load cached products for list display on cold start.
    /// Capped: the server page (50 items) replaces this immediately, so mapping
    /// thousands of rows on MainActor would be wasted work.
    func loadAll(limit: Int = 50) -> [Product] {
        guard let context = modelContext else { return [] }
        var descriptor = FetchDescriptor<CachedProduct>(
            sortBy: [SortDescriptor(\.name)]
        )
        descriptor.fetchLimit = limit
        return (try? context.fetch(descriptor))?.map { $0.toProduct() } ?? []
    }
    
    /// Products with this exact SKU (for barcode scanner), up to `limit`: enough to
    /// tell one match from several (BarcodeLookup.cacheDecision).
    /// Indexed lookup on normalizedSku — no full-table scan, no in-memory filtering.
    /// NOTE: rows cached before normalizedSku existed have nil and are missed;
    /// the server exact-search (level 2) covers them, and warm-up repopulates.
    /// Products with this barcode, as the main code or an extra or retired one, up to `limit` (like findBySku).
    func findByGtin(_ gtin: String, limit: Int = 2) -> [Product] {
        guard let context = modelContext else { return [] }
        var descriptor = FetchDescriptor<CachedProduct>(
            predicate: #Predicate<CachedProduct> { cached in
                cached.gtin == gtin
            }
        )
        descriptor.fetchLimit = limit
        let byMain = ((try? context.fetch(descriptor)) ?? []).map { $0.toProduct() }
        guard byMain.count < limit else { return byMain }
        // ponytail: extra codes are few, so the rows that have any are read and matched here
        // (no index on the encoded list); a column of codes if they grow to thousands.
        let withExtras = FetchDescriptor<CachedProduct>(predicate: #Predicate { $0.extraCodesJSON != nil })
        let byExtra = ((try? context.fetch(withExtras)) ?? [])
            .map { $0.toProduct() }
            .filter { BarcodeLookup.matches(sku: nil, gtin: nil, barcodes: $0.barcodes ?? [], variants: [gtin]) }
        return Array((byMain + byExtra.filter { extra in !byMain.contains { $0.id == extra.id } }).prefix(limit))
    }

    func findBySku(_ sku: String, limit: Int = 2) -> [Product] {
        guard let context = modelContext else { return [] }
        let lowered = sku.lowercased()
        var descriptor = FetchDescriptor<CachedProduct>(
            predicate: #Predicate<CachedProduct> { cached in
                cached.normalizedSku == lowered
            }
        )
        descriptor.fetchLimit = limit
        return ((try? context.fetch(descriptor)) ?? []).map { $0.toProduct() }
    }
    
    /// These products, in `ids` order; ids not in the cache (e.g. deleted) are skipped.
    func products(ids: [String]) -> [Product] {
        guard let context = modelContext, !ids.isEmpty else { return [] }
        let rows = (try? context.fetch(FetchDescriptor<CachedProduct>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
        return RecentProducts.ordered(rows.map { $0.toProduct() }, by: ids)
    }

    /// Check if cache has any data
    var isEmpty: Bool {
        guard let context = modelContext else { return true }
        return (try? context.fetchCount(FetchDescriptor<CachedProduct>())) == 0
    }
    
    /// Total number of cached products (for warm-up progress display)
    var cachedCount: Int {
        guard let context = modelContext else { return 0 }
        return (try? context.fetchCount(FetchDescriptor<CachedProduct>())) ?? 0
    }
    
    // MARK: - Write Operations
    
    /// Save/update an array of products from an API response.
    /// Single batch fetch for existing rows (no N+1), then update or insert.
    func saveProducts(_ products: [Product], from locationId: String?) {
        guard accepts(locationId), let context = modelContext, !products.isEmpty else { return }
        
        let ids = products.map { $0.id }
        let descriptor = FetchDescriptor<CachedProduct>(
            predicate: #Predicate<CachedProduct> { ids.contains($0.id) }
        )
        let existingById = Dictionary(
            uniqueKeysWithValues: ((try? context.fetch(descriptor)) ?? []).map { ($0.id, $0) }
        )
        
        for product in products {
            if let existing = existingById[product.id] {
                existing.update(from: product)
            } else {
                context.insert(CachedProduct(from: product))
            }
        }
        
        try? context.save()
    }
    
    /// Save/update a single product (after detail view refresh or write operation)
    func saveProduct(_ product: Product, from locationId: String?) {
        guard accepts(locationId), let context = modelContext else { return }
        let productId = product.id
        let descriptor = FetchDescriptor<CachedProduct>(
            predicate: #Predicate<CachedProduct> { $0.id == productId }
        )
        
        if let existing = try? context.fetch(descriptor).first {
            existing.update(from: product)
        } else {
            context.insert(CachedProduct(from: product))
        }
        
        try? context.save()
    }
    
    /// Editar saved the codes: GET /products/:id (the detail's refresh) doesn't carry the extra ones, and the
    /// main code may have changed, so the offline scan gets both here until the next sync sends the row.
    func setExtraCodes(_ codes: [ProductBarcode], main: String?, productId: String) {
        guard let context = modelContext,
              let row = try? context.fetch(FetchDescriptor<CachedProduct>(predicate: #Predicate { $0.id == productId })).first
        else { return }
        row.extraCodesJSON = ProductBarcode.cacheData(codes)
        row.gtin = main
        try? context.save()
    }

    /// An archived product leaves the cache at once (the next sync's removedIds would too).
    func deleteProduct(id: String) {
        guard let context = modelContext else { return }
        try? context.delete(model: CachedProduct.self, where: #Predicate<CachedProduct> { $0.id == id })
        try? context.save()
    }

    // MARK: - Delta Sync

    private static let cursorKey = "products_sync_cursor"
    private static let fullWalkKey = "products_full_walk"

    /// The cursor the last finished sync saved for this store; nil means walk everything.
    /// Also nil once a week (`needsFullWalk`); the rows stay on screen meanwhile.
    func syncCursor(for scope: ProductCacheScope) -> String? {
        guard accepts(scope.locationId), storedValue(Self.scopeKey) == scope.key,
              !ProductCacheFolders.needsFullWalk(last: storedDate(Self.fullWalkKey), now: Date()) else { return nil }
        return storedValue(Self.cursorKey)
    }

    /// When the last full sync of this store finished; nil if it never did.
    func lastSynced(for scope: ProductCacheScope) -> Date? {
        guard accepts(scope.locationId), storedValue(Self.scopeKey) == scope.key else { return nil }
        return storedDate(Self.cursorKey)
    }

    /// Writes a finished sync and its cursor in one save, so a cursor never points past
    /// rows the cache doesn't hold. Dropped if another store is open now: its own cursor stays, and resumes.
    func applySync(_ result: ProductSyncResult<Product>, for scope: ProductCacheScope) {
        guard accepts(scope.locationId), let context = modelContext, storedValue(Self.scopeKey) == scope.key else { return }

        let cachedIds = Set(((try? context.fetch(FetchDescriptor<CachedProduct>())) ?? []).map(\.id))
        let doomed = result.idsToDelete(cached: cachedIds)
        if !doomed.isEmpty {
            try? context.delete(model: CachedProduct.self, where: #Predicate<CachedProduct> { doomed.contains($0.id) })
        }

        let ids = result.upserts.map(\.id)
        let existing = (try? context.fetch(FetchDescriptor<CachedProduct>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
        let existingById = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
        for product in result.upserts {
            if let row = existingById[product.id] {
                row.update(from: product)
            } else {
                context.insert(CachedProduct(from: product))
            }
        }

        store(result.cursor, for: Self.cursorKey)
        if result.isFullWalk { store("", for: Self.fullWalkKey) }
        try? context.save()
    }

    private func metadata(_ key: String) -> SyncMetadata? {
        try? modelContext?.fetch(FetchDescriptor<SyncMetadata>(predicate: #Predicate { $0.key == key })).first
    }

    private func storedValue(_ key: String) -> String? { metadata(key)?.value }
    private func storedDate(_ key: String) -> Date? { metadata(key)?.updatedAt }

    private func store(_ value: String, for key: String) {
        if let stored = metadata(key) {
            stored.value = value
            stored.updatedAt = Date()
        } else {
            modelContext?.insert(SyncMetadata(key: key, value: value))
        }
    }

    /// The device was deactivated: every store's copy goes.
    func eraseAll() {
        clearRows()
        modelContext = nil
        locationId = nil
        try? FileManager.default.removeItem(at: root)
    }

    private func clearRows() {
        guard let context = modelContext else { return }
        do {
            try context.delete(model: CachedProduct.self)
            try context.delete(model: SyncMetadata.self)
            try context.save()
        } catch {
            print("Failed to clear product cache: \(error)")
        }
    }
}
