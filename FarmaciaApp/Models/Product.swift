import Foundation
import FarmaciaKit

// MARK: - Product

struct ProductLaboratory: Codable, Equatable, Hashable {
    let id: String
    let name: String
}

struct Product: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let sku: String?
    let categoryId: String?
    let squareProductName: String?
    let squareDescription: String?
    let squareImageUrl: String?
    let squareVariationName: String?
    let squareDataSyncedAt: Date?
    let category: Category?
    let supplierCount: Int?
    let createdAt: Date?
    
    // Price and inventory fields (from new products endpoint)
    let sellingPrice: Double?
    let currency: String?
    let totalInventory: Int?
    let averageCost: Double?
    let hasSquareSync: Bool?
    // false only for Yastás service items (no stock, no set price)
    let tracksInventory: Bool?
    /// Set: sold only at this store (hidden at the others); nil: every store.
    var soldOnlyAtLocationId: String? = nil
    /// The barcode (Square's GTIN / `upc`), when known. Several products can share one.
    var gtin: String? = nil
    /// Piezas por caja: a box product's pieces per box, the same at every store.
    var quantity: Int? = nil
    /// Sueltos: this store's loose product for this box (the API resolves it per store).
    var looseProductId: String? = nil
    /// This store's stock alert (regular sellers only) and pause; nil from an old
    /// server, and rows fall back to `StockLevel(quantity:)`.
    var stockAlert: StockAlert? = nil
    /// A linked suelto's unexpired boxes at this store (0: none to open), and the one Abrir caja opens;
    /// nil for any other product and from an old server. The box's id isn't cached.
    var boxesAvailable: Int? = nil
    var boxProductId: String? = nil
    /// Set for a medication (GET /products/:id sends the row): Editar offers "Usar nombre generado".
    var medicationDefinitionId: String? = nil
    /// The shared definition (principio activo, forma, vía, concentración) and the name "Usar nombre generado"
    /// would save. Only GET /products/:id sends them; nil from an old server.
    var medicationDefinition: MedicationDefinitionSummary? = nil
    var generatedName: String? = nil
    /// Extra and retired codes (every GET /products row; nil from GET /products/:id), scanned like `gtin`.
    var barcodes: [ProductBarcode]? = nil
    /// Product info and the name mode (GET /products/:id sends the row; medications have none of it).
    var size: String? = nil
    var isSterile: Bool? = nil
    var pieces: Int? = nil
    /// "WHOLE" or "PARTS".
    var nameMode: String? = nil
    var baseName: String? = nil
    var nameParts: [String]? = nil
    var laboratory: ProductLaboratory? = nil
    /// A medication's own fields (GET /products/:id sends the row). `presentation` is what shows (manual or
    /// derived); `manualPresentation` is the owner's override, nil when the derived one is used.
    var presentation: String? = nil
    var manualPresentation: String? = nil
    var requiresPrescription: Bool? = nil
    var isControlled: Bool? = nil
    /// Marcas conocidas (brand names customers ask for); GET /products/:id and list rows send them.
    var searchAliases: [String]? = nil
    /// Otros atributos (6c), in order. Only GET /products/:id sends them: nil means not loaded, never "none".
    var attributes: [ProductAttribute]? = nil

    /// Where Editar's medication section starts from; nil for a product that isn't a medication.
    var editMedication: ProductEditDraft.MedicationFields? {
        guard medicationDefinitionId != nil else { return nil }
        return .init(presentation: manualPresentation ?? "", requiresPrescription: requiresPrescription ?? false,
                     isControlled: isControlled ?? false)
    }

    /// Where Editar's info and name mode start from.
    var editInfo: ProductInfo {
        ProductInfo(brandName: laboratory?.name ?? "", size: size ?? "", isSterile: isSterile ?? false, pieces: pieces,
                    nameMode: NameMode(rawValue: nameMode ?? "") ?? .whole, baseName: baseName ?? "",
                    nameParts: Set((nameParts ?? []).compactMap(NamePart.init(rawValue:))))
    }

    var displayName: String {
        ProductName.display(name: name, item: squareProductName, variation: squareVariationName)
    }

    /// Item and variation ("Buscapina (10 mg 12 tab)"), so variations tell apart.
    var fullName: String {
        ProductName.full(name: name, item: squareProductName, variation: squareVariationName)
    }
    
    var displayDescription: String? {
        squareDescription
    }
    
    /// Shared currency formatter — NumberFormatter is expensive to allocate,
    /// so we create it once per currency code instead of per row render.
    private static var currencyFormatters: [String: NumberFormatter] = [:]
    private static let formatterLock = NSLock()
    
    static func currencyFormatter(for code: String) -> NumberFormatter {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        if let cached = currencyFormatters[code] { return cached }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.locale = Locale(identifier: "es_MX")
        // "$220.00", like ReportFormat.currency — es_MX writes a non-peso code as "USD 220.00".
        // Screens state the currency once per block instead.
        formatter.currencySymbol = "$"
        currencyFormatters[code] = formatter
        return formatter
    }
    
    /// Precio de venta formateado en MXN
    var formattedPrice: String? {
        guard let price = sellingPrice else { return nil }
        return Product.currencyFormatter(for: currency ?? "MXN").string(from: NSNumber(value: price))
    }
    
    /// Costo promedio formateado en MXN
    var formattedCost: String? {
        guard let cost = averageCost else { return nil }
        return Product.currencyFormatter(for: currency ?? "MXN").string(from: NSNumber(value: cost))
    }
    
    /// Profit margin percentage
    var profitMargin: Double? {
        guard let price = sellingPrice, let cost = averageCost else { return nil }
        return Margin.percent(price: price, cost: cost)
    }
    
    // NOTE: deliberately NO custom `==` — the synthesized memberwise equality
    // is required so SwiftUI invalidates list rows when price, stock, or the
    // image URL change. An id-only `==` made updated rows compare "equal"
    // and SwiftUI skipped re-rendering them (stale price/stock/image).

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Create Product Response

struct CreateProductResponse: Decodable {
    let product: Product
    let squareSynced: Bool
    let squareItemId: String?
    let squareVariationId: String?
    let inventoryCreated: Bool
}

// MARK: - Update Price Response

struct UpdatePriceResponse: Decodable {
    let product: Product
    let previousPrice: Double?
    let newPrice: Double
    let squareSynced: Bool
}

// MARK: - Category

struct Category: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let squareCategoryId: String?
    
    static func == (lhs: Category, rhs: Category) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Supplier

struct Supplier: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let normalizedName: String?
    let initials: [String]?
    let contactInfo: String?
    let isActive: Bool?
    let createdAt: Date?
    let updatedAt: Date?
    
    static func == (lhs: Supplier, rhs: Supplier) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Product List Response (paginated)

/// GET /products/sync: rows shaped like the list's, ids to drop, the next cursor.
struct ProductSyncResponse: Decodable {
    let data: [Product]
    let removedIds: [String]
    let cursor: String
    let hasMore: Bool
}

/// GET /products/loose-links: this store's box → suelto pairs, each a /products row.
struct LooseLinkPair: Decodable, Identifiable, Equatable, Hashable {
    let box: Product
    let loose: Product
    /// A box has one suelto per store.
    var id: String { box.id }

    /// For `navigationDestination(item:)`.
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct LooseLinkListResponse: Decodable {
    let data: [LooseLinkPair]
}

struct ProductListResponse: Decodable {
    let data: [Product]
    let count: Int
    // Pagination metadata (present when backend paginates)
    let page: Int?
    let limit: Int?
    let totalCount: Int?
    let totalPages: Int?
    let hasMore: Bool?
    // Barcode scanner hint: true if exact SKU matched, false if fell back to contains
    let exactMatch: Bool?
}

// MARK: - Sync to Square Response

struct SyncToSquareResponse: Decodable {
    let success: Bool
    let message: String?
    let data: SyncToSquareData?
}

struct SyncToSquareData: Decodable {
    let total: Int
    let synced: Int
    let failed: Int
}

// MARK: - Supplier List Response

struct SupplierListResponse: Decodable {
    let data: [Supplier]
    let count: Int
}

// MARK: - Create Supplier

struct CreateSupplierRequest: Encodable {
    let name: String
}

struct CreateSupplierResponse: Decodable {
    let success: Bool
    let supplier: Supplier
}

// MARK: - Product Supplier (from SupplierProduct table)

struct ProductSupplier: Decodable, Identifiable {
    let id: String
    let name: String
    let contactInfo: String?
    let isActive: Bool?
    let cost: String
    let isPreferred: Bool
    let notes: String?
    
    var costDouble: Double {
        Double(cost) ?? 0
    }
    
    var formattedCost: String {
        String(format: "$%.2f", costDouble)
    }
}

struct ProductSuppliersResponse: Decodable {
    let success: Bool
    let suppliers: [ProductSupplier]
}

// MARK: - Supplier Cost History (from SupplierCostHistory table)

struct CostHistoryEntry: Decodable, Identifiable {
    let id: String
    let cost: String
    let effectiveAt: Date
    let createdAt: Date
    let source: String
    let isCurrent: Bool
    
    var costDouble: Double {
        Double(cost) ?? 0
    }
    
    var formattedCost: String {
        String(format: "$%.2f", costDouble)
    }
    
    var sourceLabel: String {
        switch source {
        case "MIGRATION": return "Migración"
        case "INVENTORY_UPDATE": return "Actualización de Inventario"
        case "MANUAL": return "Manual"
        default: return source
        }
    }
}

struct SupplierCostHistoryGroup: Decodable, Identifiable {
    let supplierId: String
    let supplierName: String
    let costHistory: [CostHistoryEntry]
    
    var id: String { supplierId }
    
    var currentCost: CostHistoryEntry? {
        costHistory.first { $0.isCurrent }
    }
    
    var latestCost: CostHistoryEntry? {
        costHistory.first // Already sorted by effectiveAt desc from backend
    }
    
    var costTrend: (change: Double, percent: Double)? {
        guard costHistory.count >= 2,
              let latest = costHistory.first,
              let previous = costHistory.dropFirst().first else { return nil }
        let change = latest.costDouble - previous.costDouble
        let percent = previous.costDouble > 0 ? (change / previous.costDouble) * 100 : 0
        return (change, percent)
    }
}

struct ProductCostHistoryResponse: Decodable {
    let success: Bool
    let suppliers: [SupplierCostHistoryGroup]
}

// MARK: - Supplier Catalog Item (for Purchase Orders / Shopping List)

struct SupplierCatalogItem: Decodable, Identifiable {
    let productId: String
    let productName: String
    let sku: String?
    let imageUrl: String?
    let lastCost: String
    let isPreferred: Bool
    let notes: String?
    let currentStock: Int
    
    var id: String { productId }
    
    var lastCostDouble: Double {
        Double(lastCost) ?? 0
    }
    
    var formattedCost: String {
        String(format: "$%.2f", lastCostDouble)
    }
    
    var isLowStock: Bool {
        currentStock > 0 && currentStock < 10
    }
    
    var isOutOfStock: Bool {
        currentStock <= 0
    }
}

struct SupplierCatalogResponse: Decodable {
    let success: Bool
    let products: [SupplierCatalogItem]
}
