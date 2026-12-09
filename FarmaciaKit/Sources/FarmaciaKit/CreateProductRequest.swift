import Foundation

// MARK: - Create Product Request
//
// POST /products. `clientRequestId` is one UUID per create the user is making
// (kept across retries of it), so a retry after a lost response gets the product
// already created instead of a second one. `soldAtAllLocations: false` sells the
// product only at `locationId` (e.g. a single toy) and hides it at other stores.

public struct CreateProductRequest: Encodable, Equatable, Sendable {
    public let name: String
    public let sku: String?
    /// The barcode (8/12/13/14 digits); the server sends it to Square as the variation's `upc`.
    public let gtin: String?
    public let description: String?
    public let sellingPrice: Double
    public let costPrice: Double?
    public let initialStock: Int?
    public let supplierId: String?
    public let locationId: String?
    public let syncToSquare: Bool
    public let soldAtAllLocations: Bool
    /// The initial stock's lote and caducidad (LocalDay YYYY-MM-DD); only with stock, since the API refuses them without.
    public let batchNumber: String?
    public let expiryDate: String?
    public let clientRequestId: String
    public let categoryId: String?
    public let manualName: String?
    public let labName: String?
    public let manualPresentation: String?
    /// The presentación when no definition goes with it: the server reads manualPresentation only with one.
    public let presentation: String?
    public let searchAliases: [String]?
    public let medication: Medication?
    /// The server trims a lote, then keeps its first 100 characters.
    public static let lotMaxLength = 100

    public init(
        name: String,
        sku: String?,
        gtin: String? = nil,
        description: String?,
        sellingPrice: Double,
        costPrice: Double?,
        initialStock: Int?,
        supplierId: String?,
        locationId: String?,
        syncToSquare: Bool,
        soldAtAllLocations: Bool = true,
        batchNumber: String = "",
        expiryDate: Date? = nil,
        clientRequestId: String,
        categoryId: String? = nil,
        medicationInfo: MedicationInfoDraft.Body? = nil,
        brandName: String? = nil
    ) {
        self.name = name
        self.sku = sku
        self.gtin = gtin
        self.description = description
        self.sellingPrice = sellingPrice
        self.costPrice = costPrice
        self.initialStock = initialStock
        self.supplierId = supplierId
        self.locationId = locationId
        self.syncToSquare = syncToSquare
        self.soldAtAllLocations = soldAtAllLocations
        let lot = String(batchNumber.trimmingCharacters(in: .whitespaces).prefix(Self.lotMaxLength))
        self.batchNumber = initialStock == nil || lot.isEmpty ? nil : lot
        self.expiryDate = initialStock == nil ? nil : expiryDate.map { LocalDay.string(from: $0) }
        self.clientRequestId = clientRequestId
        self.categoryId = categoryId
        // A definition makes the server derive the name; manualName keeps the one typed.
        manualName = medicationInfo?.medication == nil ? nil : name
        // Marca: a medicine's laboratorio, or Información del producto's marca (NewProductInfoDraft.labName).
        labName = medicationInfo?.labName ?? brandName
        manualPresentation = medicationInfo?.manualPresentation
        presentation = medicationInfo?.medication == nil ? medicationInfo?.manualPresentation : nil
        searchAliases = medicationInfo?.searchAliases
        medication = medicationInfo?.medication
    }

    /// The MedicationDefinition found or created with the product (MedicationInfoDraft).
    public struct Medication: Encodable, Equatable, Sendable {
        public struct Ingredient: Encodable, Equatable, Sendable {
            public var name: String
            public var concentrationValue: Decimal?
            public var concentrationUnit: String?
        }
        public var name: String
        public var form: String
        public var route: String
        public var strength: String
        public var activeIngredients: [Ingredient]
    }
}
