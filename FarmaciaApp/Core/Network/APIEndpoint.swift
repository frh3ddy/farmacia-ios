import Foundation
import FarmaciaKit

// MARK: - HTTP Method

enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
    case patch = "PATCH"
}

// MARK: - API Endpoint

enum APIEndpoint {
    
    // MARK: - Setup Endpoints
    case setupStatus
    case setupSyncLocations   // Sync locations from Square during setup
    case initialSetup
    
    // MARK: - Auth Endpoints
    case deviceActivate
    case pinLogin
    case pinRefresh
    case switchLocation
    case currentUser
    case logout
    case auditLogs
    case listDevices
    case deactivateDevice(deviceId: String)
    case unlockDevice(deviceId: String)
    
    // MARK: - Employee Endpoints
    case createEmployee
    case listEmployees
    case getEmployee(id: String)
    case updateEmployee(id: String)
    case deleteEmployee(id: String)
    case resetPIN(employeeId: String)
    case setPassword(employeeId: String)
    case changeOwnPassword
    case recoverPassword
    case recoveryCodes
    case assignLocations(employeeId: String)
    case updateEmployeeLocation(employeeId: String, locationId: String)
    case removeEmployeeLocation(employeeId: String, locationId: String)
    
    // MARK: - Inventory Endpoints
    case receiveInventory
    case getReceiving(id: String)
    case listReceivingsByLocation(locationId: String)
    case listReceivingsByProduct(productId: String)
    case receivingSummary(locationId: String)
    case retrySquareSync(receivingId: String)
    case fixReceivingCost(receivingId: String)
    case receivingCostPreview(receivingId: String)
    /// "Deshacer" a receiving made in the last hour (ReceivingReversalResponse).
    case reverseReceiving(receivingId: String)
    
    // MARK: - Adjustment Endpoints
    case createAdjustment
    case adjustmentDamage
    case adjustmentTheft
    case adjustmentExpired
    case adjustmentFound
    case adjustmentReturn
    case adjustmentCountCorrection
    case adjustmentWriteOff
    case getAdjustment(id: String)
    case adjustmentsByProduct(productId: String)
    case adjustmentsByLocation(locationId: String)
    case retryAdjustmentSquareSync(adjustmentId: String)
    
    // MARK: - Reports Endpoints
    case cogsReport
    case valuationReport
    case profitMarginReport
    case adjustmentImpactReport
    case receivingSummaryReport
    case profitLossReport
    case dashboardReport
    /// `?locationId=&days=`: orders per weekday × hour (BusyHours). Owner/manager.
    case busyHoursReport
    
    // MARK: - Expense Endpoints
    case createExpense
    case createPayrollExpense
    case listExpenses
    case getExpense(id: String)
    case updateExpense(id: String)
    case deleteExpense(id: String)
    case expenseSummary
    case expenseTypes
    case upcomingExpenses
    case pendingExpenses
    case payUpcomingExpense(id: String)
    case recurringExpenses
    case createRecurringExpense
    case updateRecurringExpense(id: String)
    case deleteRecurringExpense(id: String)

    // MARK: - Yastás
    case yastasWallet(locationId: String)
    case yastasOpeningBalance(locationId: String)
    case yastasOperations
    case yastasWithdrawal
    case yastasTransfer
    case yastasLoad
    case yastasMovements(locationId: String)
    case yastasCommissions
    case createYastasCommission
    case confirmYastasCommission(id: String)
    
    // MARK: - Labor / Payroll Endpoints (Square Team + Labor API)
    case laborTeamMembers
    case laborPayrollSummary
    case laborActiveShifts
    case payrollConfig
    case updatePayrollConfig
    case laborUpdateShift(id: String)
    case laborDeleteShift(id: String)
    
    // MARK: - Inventory Aging Endpoints
    case agingSummary
    case agingProducts
    case agingLocation
    case agingCategory
    case agingSignals
    case agingExpiring
    case agingClearCache
    case purchaseNeeds
    case receivingPlan
    case updateReceivingPlan
    case stockRules
    case updateStockRules
    case storeSetup
    case pauseSuggestions
    case dismissPauseSuggestions
    case pauseProducts
    
    // MARK: - Reconciliation Endpoints
    case reconcileProduct(productId: String)
    case reconcileLocation(locationId: String)
    case consumptionSummary(productId: String)
    case saleItemConsumption(saleItemId: String)
    case verifyFIFO(saleId: String)
    case batchDetail(batchId: String)
    case setLotExpiry(batchId: String)
    
    // MARK: - Location Endpoints
    case listLocations
    case getLocation(id: String)
    
    // MARK: - Product Endpoints
    case listProducts
    case getProduct(id: String)
    case createProduct
    case updateProductPrice(id: String)
    /// Editar producto (S38, owner): only the changed fields (ProductEditDraft.Body).
    case updateProduct(id: String)
    /// Flat list with parentId (CategoryTree).
    case productCategories
    /// Archivar / Desarchivar (owner, no body). Archive is refused while any store has stock.
    case archiveProduct(id: String)
    case unarchiveProduct(id: String)
    case mergePreview(id: String)
    case mergeProduct(id: String)
    case productBarcodes(id: String)
    case setProductBarcodes(id: String)
    /// Otros atributos (6c, owner): replaces the whole list. The detail GET carries them.
    case setProductAttributes(id: String)
    /// Suggestion chips (`?categoryId=` only for a category that exists: an unknown one is 404).
    case productAttributeKeys
    /// Editar (owner): POST `{ definitionId }` or `{ definition }` links a product that has no definition yet.
    case linkMedication(id: String)
    /// Editar (owner): PUT moves a linked product to another definition ("solo este producto"), same body as POST.
    case relinkMedication(id: String)
    /// Owner/manager: the definition the server already has for these ingredients, strength, form and route (or null).
    case matchMedicationDefinition
    /// "Detectado del nombre" (owner/manager): POST `{ name }` → `{ data: { suggestion | null } }`. Not replayed.
    case parseProductName
    /// Editar (owner): the same suggestion for a saved product; 400 ALREADY_A_MEDICATION when linked.
    case medicationSuggestion(id: String)
    /// Marcas conocidas (owner/manager): PATCH `{ searchAliases }` replaces the list.
    case setSearchAliases(id: String)
    /// The forms/routes, and every active ingredient (filtered in the app).
    case medicationOptions
    case activeIngredients
    case createCategory
    /// Sueltos: links (or with null, unlinks) a box to its suelto at the session's store.
    case setLooseLink(productId: String)
    /// Stock alerts O5: POST pauses at the body's store, DELETE (`?locationId=`) resumes.
    case pauseProduct(id: String)
    case resumeProduct(id: String)
    case listLooseLinks
    /// Transferencias: many products to another store in one shipment (TransferBatchRequest).
    case sendTransfers
    /// This store's stock for a saved list's products, in one call (TransferStockRequest).
    case transferStock
    case transferPositions
    /// `?locationId=&status=`: shipments where the store is either side.
    case listShipments
    case transferSuggestions
    case breakBulk
    case automaticOpenings
    case retryTransferSquareSync(transferId: String)
    case receiveShipment(id: String)
    case uploadProductImage(id: String)
    case productSuppliers(productId: String)
    /// PUT marks it by hand, DELETE clears the mark.
    case preferredSupplier(productId: String)
    case clearPreferredSupplier(productId: String)
    /// POST: a price without receiving (SupplierQuote).
    case quoteSupplier(productId: String)
    case productCostHistory(productId: String)
    /// Every open store's stock of the product (StoreStock). Never sends locationId.
    case productStock(productId: String)
    case supplierCatalog(supplierId: String)
    case syncProductsToSquare
    case productCounts
    case productFacets
    /// Delta sync: the store's products changed since an opaque cursor (ProductSync).
    case productDeltaSync
    
    // MARK: - Supplier Endpoints
    case listSuppliers
    case createSupplier

    // MARK: - Conteo general (stock counts)
    case stockCountStart
    case stockCountActive
    case stockCountEnd(id: String)
    case stockCountEntry(id: String)
    /// One product's entry in the session (`?productId=`), or null when it isn't counted yet.
    case stockCountProductEntry(id: String)
    case stockCountUncounted(id: String)
    case stockCountZero(id: String)
    case stockCountList
    case stockCountReport(id: String)
    case stockCountProfitChoice(id: String)
    /// The product's lots at the store (remaining units by caducidad + lote), to pre-fill a count.
    case inventoryLots
    
    // MARK: - Properties
    
    var path: String {
        switch self {
        // Setup
        case .setupStatus: return "/auth/setup/status"
        case .setupSyncLocations: return "/auth/setup/sync-locations"
        case .initialSetup: return "/auth/setup/initial"
            
        // Auth
        case .deviceActivate: return "/auth/device/activate"
        case .pinLogin: return "/auth/pin"
        case .pinRefresh: return "/auth/pin/refresh"
        case .switchLocation: return "/auth/switch-location"
        case .currentUser: return "/auth/me"
        case .logout: return "/auth/logout"
        case .auditLogs: return "/auth/audit-logs"
        case .listDevices: return "/auth/devices"
        case .deactivateDevice(let deviceId): return "/auth/device/\(deviceId)/deactivate"
        case .unlockDevice(let id): return "/auth/device/\(id)/unlock"
            
        // Employees
        case .createEmployee, .listEmployees: return "/employees"
        case .getEmployee(let id), .updateEmployee(let id), .deleteEmployee(let id): return "/employees/\(id)"
        case .resetPIN(let id): return "/employees/\(id)/pin"
        case .setPassword(let id): return "/employees/\(id)/password"
        case .changeOwnPassword: return "/auth/password/change"
        case .recoverPassword: return "/auth/password/recover"
        case .recoveryCodes: return "/auth/recovery-codes"
        case .assignLocations(let id): return "/employees/\(id)/locations"
        case .updateEmployeeLocation(let id, let store), .removeEmployeeLocation(let id, let store): return "/employees/\(id)/locations/\(store)"
            
        // Inventory Receiving
        case .receiveInventory: return "/inventory/receive"
        case .getReceiving(let id): return "/inventory/receive/\(id)"
        case .listReceivingsByLocation(let locationId): return "/inventory/receive/location/\(locationId)"
        case .listReceivingsByProduct(let productId): return "/inventory/receive/product/\(productId)"
        case .receivingSummary(let locationId): return "/inventory/receive/location/\(locationId)/summary"
        case .retrySquareSync(let id): return "/inventory/receive/\(id)/retry-square-sync"
        case .fixReceivingCost(let id): return "/inventory/receive/\(id)/cost"
        case .receivingCostPreview(let id): return "/inventory/receive/\(id)/cost-preview"
        case .reverseReceiving(let id): return "/inventory/receive/\(id)/reverse"
            
        // Adjustments
        case .createAdjustment: return "/inventory/adjustments"
        case .adjustmentDamage: return "/inventory/adjustments/damage"
        case .adjustmentTheft: return "/inventory/adjustments/theft"
        case .adjustmentExpired: return "/inventory/adjustments/expired"
        case .adjustmentFound: return "/inventory/adjustments/found"
        case .adjustmentReturn: return "/inventory/adjustments/return"
        case .adjustmentCountCorrection: return "/inventory/adjustments/count-correction"
        case .adjustmentWriteOff: return "/inventory/adjustments/write-off"
        case .getAdjustment(let id): return "/inventory/adjustments/\(id)"
        case .adjustmentsByProduct(let productId): return "/inventory/adjustments/product/\(productId)"
        case .adjustmentsByLocation(let locationId): return "/inventory/adjustments/location/\(locationId)"
        case .retryAdjustmentSquareSync(let id): return "/inventory/adjustments/\(id)/retry-square-sync"
            
        // Reports
        case .cogsReport: return "/inventory/reports/cogs"
        case .valuationReport: return "/inventory/reports/valuation"
        case .profitMarginReport: return "/inventory/reports/profit-margin"
        case .adjustmentImpactReport: return "/inventory/reports/adjustment-impact"
        case .receivingSummaryReport: return "/inventory/reports/receiving-summary"
        case .profitLossReport: return "/inventory/reports/profit-loss"
        case .dashboardReport: return "/inventory/reports/dashboard"
        case .busyHoursReport: return "/inventory/reports/busy-hours"
            
        // Expenses
        case .createExpense, .listExpenses: return "/expenses"
        case .createPayrollExpense: return "/expenses/payroll"
        case .getExpense(let id), .updateExpense(let id), .deleteExpense(let id): return "/expenses/\(id)"
        case .expenseSummary: return "/expenses/summary/report"
        case .expenseTypes: return "/expenses/types/list"
        case .upcomingExpenses: return "/expenses/upcoming"
        case .payUpcomingExpense(let id): return ExpenseQuery.payPath(occurrenceId: id)
        case .pendingExpenses: return "/expenses/pending"
        case .recurringExpenses, .createRecurringExpense: return "/expenses/recurring"
        case .updateRecurringExpense(let id), .deleteRecurringExpense(let id): return "/expenses/recurring/\(id)"

        // Yastás
        case .yastasWallet(let locationId): return "/yastas/wallets/\(locationId)"
        case .yastasOpeningBalance(let locationId): return "/yastas/wallets/\(locationId)/opening-balance"
        case .yastasOperations: return "/yastas/operations"
        case .yastasWithdrawal: return "/yastas/operations/out"
        case .yastasTransfer: return "/yastas/wallet-transfers"
        case .yastasLoad: return "/yastas/wallet-loads"
        case .yastasMovements(let locationId): return "/yastas/wallets/\(locationId)/movements"
        case .yastasCommissions, .createYastasCommission: return "/yastas/settlements"
        case .confirmYastasCommission(let id): return "/yastas/settlements/\(id)"
            
        // Labor / Payroll
        case .laborTeamMembers: return "/labor/team-members"
        case .laborPayrollSummary: return "/labor/payroll-summary"
        case .laborActiveShifts: return "/labor/active-shifts"
        case .payrollConfig, .updatePayrollConfig: return "/expenses/payroll-config"
        case .laborUpdateShift(let id): return "/labor/shifts/\(id)"
        case .laborDeleteShift(let id): return "/labor/shifts/\(id)"
            
        // Inventory Aging
        case .agingSummary: return "/inventory/aging/summary"
        case .agingProducts: return "/inventory/aging/products"
        case .agingLocation: return "/inventory/aging/location"
        case .agingCategory: return "/inventory/aging/category"
        case .agingSignals: return "/inventory/aging/signals"
        case .purchaseNeeds: return "/inventory/purchase-needs"
        case .receivingPlan, .updateReceivingPlan: return "/inventory/receiving-plan"
        case .stockRules, .updateStockRules: return "/inventory/stock-alert-settings"
        case .storeSetup: return "/store-setup/checklist"
        case .pauseSuggestions: return "/inventory/pause-suggestions"
        case .dismissPauseSuggestions: return "/inventory/pause-suggestions/dismiss"
        case .pauseProducts: return "/products/pause"
        case .agingExpiring: return "/inventory/aging/expiring"
        case .agingClearCache: return "/inventory/aging/clear-cache"
            
        // Reconciliation
        case .reconcileProduct(let productId): return "/inventory/reconciliation/product/\(productId)"
        case .reconcileLocation(let locationId): return "/inventory/reconciliation/location/\(locationId)"
        case .consumptionSummary(let productId): return "/inventory/reconciliation/consumption/\(productId)"
        case .saleItemConsumption(let saleItemId): return "/inventory/reconciliation/sale-item/\(saleItemId)"
        case .batchDetail(let batchId): return "/inventory/reports/batch/\(batchId)"
        case .setLotExpiry(let batchId): return "/inventory/lots/\(batchId)"
        case .verifyFIFO(let saleId): return "/inventory/reconciliation/verify-fifo/\(saleId)"
            
        // Locations
        case .listLocations: return "/locations"
        case .getLocation(let id): return "/locations/\(id)"
            
        // Products
        case .listProducts: return "/products"
        case .getProduct(let id): return "/products/\(id)"
        case .createProduct: return "/products"
        case .updateProductPrice(let id): return "/products/\(id)/price"
        case .updateProduct(let id): return "/products/\(id)"
        case .productCategories: return "/products/categories"
        case .archiveProduct(let id): return "/products/\(id)/archive"
        case .unarchiveProduct(let id): return "/products/\(id)/unarchive"
        case .mergePreview(let id): return "/products/\(id)/merge-preview"
        case .mergeProduct(let id): return "/products/\(id)/merge"
        case .productBarcodes(let id), .setProductBarcodes(let id): return "/products/\(id)/barcodes"
        case .setProductAttributes(let id): return "/products/\(id)/attributes"
        case .productAttributeKeys: return "/products/attribute-keys"
        case .linkMedication(let id), .relinkMedication(let id): return "/products/\(id)/medication"
        case .matchMedicationDefinition: return "/products/medication-definitions/match"
        case .parseProductName: return "/products/parse-name"
        case .medicationSuggestion(let id): return "/products/\(id)/medication-suggestion"
        case .setSearchAliases(let id): return "/products/\(id)/search-aliases"
        case .medicationOptions: return "/products/medication-options"
        case .activeIngredients: return "/products/active-ingredients"
        case .createCategory: return "/products/categories"
        case .setLooseLink(let id): return "/products/\(id)/loose-link"
        case .pauseProduct(let id), .resumeProduct(let id): return "/products/\(id)/pause"
        case .listLooseLinks: return "/products/loose-links"
        case .sendTransfers: return "/transfers/batch"
        case .transferStock: return "/transfers/stock"
        case .transferPositions: return "/transfers/positions"
        case .listShipments: return "/transfers/shipments"
        case .transferSuggestions: return "/transfers/suggestions"
        case .breakBulk: return "/inventory/break-bulk"
        case .automaticOpenings: return "/inventory/break-bulk/automatic"
        case .retryTransferSquareSync(let id): return "/transfers/\(id)/retry-square-sync"
        case .receiveShipment(let id): return "/transfers/shipments/\(id)/receive"
        case .uploadProductImage(let id): return "/products/\(id)/image"
        case .productSuppliers(let productId), .quoteSupplier(let productId): return "/products/\(productId)/suppliers"
        case .preferredSupplier(let productId), .clearPreferredSupplier(let productId): return "/products/\(productId)/preferred-supplier"
        case .productCostHistory(let productId): return "/products/\(productId)/cost-history"
        case .productStock(let productId): return "/products/\(productId)/stock"
        case .supplierCatalog(let supplierId): return "/products/supplier-catalog/\(supplierId)"
        case .syncProductsToSquare: return "/products/sync-to-square"
        case .productCounts: return "/products/counts"
        case .productFacets: return "/products/facets"
        case .productDeltaSync: return "/products/sync"
            
        // Suppliers
        case .listSuppliers, .createSupplier: return "/admin/inventory/cutover/suppliers"

        // Conteo general
        case .stockCountStart, .stockCountList: return "/inventory/stock-counts"
        case .stockCountReport(let id): return "/inventory/stock-counts/\(id)/report"
        case .stockCountProfitChoice(let id): return "/inventory/stock-counts/\(id)/profit-choice"
        case .stockCountActive: return "/inventory/stock-counts/active"
        case .stockCountEnd(let id): return "/inventory/stock-counts/\(id)/end"
        case .stockCountEntry(let id), .stockCountProductEntry(let id): return "/inventory/stock-counts/\(id)/entries"
        case .stockCountUncounted(let id): return "/inventory/stock-counts/\(id)/uncounted"
        case .stockCountZero(let id): return "/inventory/stock-counts/\(id)/zero"
        case .inventoryLots: return "/inventory/lots"
        }
    }
    
    var method: HTTPMethod {
        switch self {
        // Setup
        case .setupStatus:
            return .get
        case .setupSyncLocations, .initialSetup:
            return .post
            
        // Auth
        case .deviceActivate, .pinLogin, .pinRefresh, .switchLocation, .logout, .deactivateDevice, .unlockDevice:
            return .post
        case .currentUser, .auditLogs, .listDevices:
            return .get
            
        // Employees
        case .createEmployee, .resetPIN, .assignLocations, .setPassword, .changeOwnPassword, .recoverPassword:
            return .post
        case .listEmployees, .getEmployee, .recoveryCodes:
            return .get
        case .updateEmployee, .updateEmployeeLocation:
            return .put
        case .deleteEmployee, .removeEmployeeLocation:
            return .delete
            
        // Inventory Receiving
        case .receiveInventory, .retrySquareSync, .fixReceivingCost, .reverseReceiving:
            return .post
        case .getReceiving, .receivingCostPreview, .listReceivingsByLocation, .listReceivingsByProduct, .receivingSummary:
            return .get
            
        // Adjustments
        case .createAdjustment, .adjustmentDamage, .adjustmentTheft, .adjustmentExpired,
             .adjustmentFound, .adjustmentReturn, .adjustmentCountCorrection, .adjustmentWriteOff:
            return .post
        case .getAdjustment, .adjustmentsByProduct, .adjustmentsByLocation:
            return .get
        case .retryAdjustmentSquareSync:
            return .post
            
        // Reports
        case .cogsReport, .valuationReport, .profitMarginReport, .adjustmentImpactReport,
             .receivingSummaryReport, .profitLossReport, .dashboardReport, .busyHoursReport:
            return .get
            
        // Inventory Aging
        case .agingSummary, .agingProducts, .agingLocation, .agingCategory, .agingSignals, .agingExpiring,
             .purchaseNeeds, .pauseSuggestions, .receivingPlan, .stockRules, .storeSetup:
            return .get
        case .agingClearCache, .dismissPauseSuggestions, .pauseProducts:
            return .post
            
        // Expenses
        case .createExpense, .createPayrollExpense, .payUpcomingExpense, .createRecurringExpense:
            return .post
        case .listExpenses, .getExpense, .expenseSummary, .expenseTypes, .upcomingExpenses, .pendingExpenses, .recurringExpenses:
            return .get
        case .updateExpense, .updateRecurringExpense:
            return .put
        case .deleteExpense, .deleteRecurringExpense:
            return .delete

        // Yastás
        case .yastasWallet, .yastasOperations, .yastasMovements, .yastasCommissions:
            return .get
        case .yastasOpeningBalance, .yastasWithdrawal, .yastasTransfer, .yastasLoad, .createYastasCommission:
            return .post
        case .confirmYastasCommission:
            return .patch
            
        // Labor / Payroll
        case .laborTeamMembers, .laborPayrollSummary, .laborActiveShifts, .payrollConfig:
            return .get
        case .laborUpdateShift, .updatePayrollConfig:
            return .put
        case .laborDeleteShift:
            return .delete
            
        // Reconciliation
        case .reconcileProduct, .reconcileLocation, .consumptionSummary,
             .saleItemConsumption, .verifyFIFO, .batchDetail:
            return .get
            
        // Locations
        case .listLocations, .getLocation:
            return .get
            
        // Products
        case .listProducts, .getProduct, .productSuppliers, .productCostHistory, .supplierCatalog,
             .productCounts, .productFacets, .productDeltaSync, .productStock, .listLooseLinks, .productCategories, .productBarcodes,
             .mergePreview, .productAttributeKeys, .medicationOptions, .activeIngredients, .medicationSuggestion:
            return .get
        case .archiveProduct, .unarchiveProduct, .createCategory, .mergeProduct, .linkMedication, .matchMedicationDefinition,
             .parseProductName:
            return .post
        case .setProductBarcodes, .setProductAttributes, .relinkMedication, .updateReceivingPlan, .preferredSupplier:
            return .put
        case .createProduct, .syncProductsToSquare, .createSupplier, .quoteSupplier:
            return .post
        case .updateProductPrice, .setLooseLink, .updateProduct, .setSearchAliases, .setLotExpiry, .updateStockRules:
            return .patch
        case .pauseProduct:
            return .post
        case .resumeProduct, .clearPreferredSupplier:
            return .delete
        case .sendTransfers, .transferStock, .transferPositions, .receiveShipment, .retryTransferSquareSync, .breakBulk:
            return .post
        case .listShipments, .transferSuggestions, .automaticOpenings:
            return .get
        case .uploadProductImage:
            return .post
            
        // Suppliers
        case .listSuppliers:
            return .get

        // Conteo general
        case .stockCountActive, .stockCountList, .stockCountReport, .stockCountUncounted, .inventoryLots, .stockCountProductEntry:
            return .get
        case .stockCountStart, .stockCountEnd, .stockCountProfitChoice, .stockCountEntry, .stockCountZero:
            return .post
        }
    }
    
    var requiresDeviceToken: Bool {
        switch self {
        case .deviceActivate, .recoverPassword, .setupStatus, .setupSyncLocations, .initialSetup:
            return false
        default:
            return true
        }
    }
    
    var requiresSessionToken: Bool {
        switch self {
        case .deviceActivate, .recoverPassword, .pinLogin, .setupStatus, .setupSyncLocations, .initialSetup:
            return false
        default:
            return true
        }
    }
}
