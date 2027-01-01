import SwiftUI
import FarmaciaKit
import os

// MARK: - Create Product View Model

@MainActor
class CreateProductViewModel: ObservableObject {
    // Form fields
    @Published var name = ""
    @Published var sku = ""
    @Published var gtin = ""
    @Published var description = ""
    @Published var sellingPrice: Double?
    @Published var costPrice: Double?
    @Published var initialStock: Int?
    @Published var syncToSquare = true
    @Published var soldAtAllLocations = true
    @Published var selectedSupplier: Supplier?
    /// The initial stock's lote and caducidad; sent only with stock.
    @Published var batchNumber = ""
    @Published var expiryMonth: MonthYear?
    /// Categoría / Subcategoría ("" = none); the category is the subcategory when one is picked.
    @Published var categoryPick = ""
    @Published var subcategoryPick = ""
    @Published var tree: CategoryTree?
    /// Información del medicamento: sent only under a medication category.
    @Published var medicationInfo = MedicationInfoDraft()
    @Published var forms = MedicationLabels.forms
    @Published var routes = MedicationLabels.routes
    /// Información del producto: any other category (FarmaciaKit `NewProductInfoDraft`), owner only.
    @Published var productInfo = NewProductInfoDraft()
    /// GET /products/attribute-keys for the category, for the card's key chips.
    @Published var attributeKeys: [String] = []
    /// Turns a principio typed by an alias into the listed one; empty when the list can't load.
    private var knownIngredients: [ActiveIngredient] = []
    /// One per product being created: a retry (or the offline queue's replay) of this create reuses it.
    let clientRequestId = UUID().uuidString

    var categoryId: String? { CategoryTree.categoryId(category: categoryPick, subcategory: subcategoryPick) }

    var isMedicationCategory: Bool { tree?.isMedication(categoryId) ?? false }

    // State
    @Published var isSubmitting = false
    @Published var showError = false
    @Published var errorMessage = ""
    /// Something to read after creating (offline queue, photo trouble):
    /// shown as an alert instead of the button's checkmark.
    @Published var showSuccess = false
    @Published var successMessage = ""
    /// Created with nothing to report: the button shows a checkmark, then the sheet closes.
    @Published var isDone = false
    @Published var suppliers: [Supplier] = []
    /// The product the server created (not set when the create was queued
    /// offline): the view reports it so Productos lists it right away.
    @Published var createdProduct: Product?

    private let apiClient = APIClient.shared

    func loadSuppliers() async {
        do {
            let response: SupplierListResponse = try await apiClient.request(endpoint: .listSuppliers)
            suppliers = response.data
        } catch {
            // Optional — the picker just shows empty if this fails.
            Logger.app.error("Failed to load suppliers: \(error)")
        }
    }

    /// Quiet on failure: the pickers just don't show.
    func loadCategories() async {
        guard let response: ProductCategoriesResponse = try? await apiClient.request(endpoint: .productCategories) else { return }
        tree = CategoryTree(response.categories)
    }

    /// "+ Nueva categoría/subcategoría" created one: add it to the pickers and pick it (a subcategory keeps its
    /// category, which is already the picked one).
    func addCategory(_ created: ProductCategory) {
        tree = tree?.adding(created)
        let picks = CategoryTree.picks(afterCreating: created)
        categoryPick = picks.category
        subcategoryPick = picks.subcategory
    }

    /// The card's fields follow the picked category and subcategory (by name: the board's ATTRS table).
    func useInfoTemplate() {
        let category = tree?.categories.first { $0.id == categoryPick }?.name
        let subcategory = tree?.subcategories(of: categoryPick).first { $0.id == subcategoryPick }?.name
        productInfo.useTemplate(category: category, subcategory: subcategory)
    }

    /// The key chips; quiet on failure (the board's own chips show instead).
    func loadAttributeKeys() async {
        guard let categoryId else { attributeKeys = []; return }
        do {
            let response: AttributeKeysResponse = try await apiClient.request(
                endpoint: .productAttributeKeys, queryParams: ["categoryId": categoryId])
            attributeKeys = response.data.keys.map(\.key)
        } catch {
            if !NetworkError.isCancellation(error) { attributeKeys = [] }
        }
    }

    /// Forms, routes and the ingredient list for the medicine card; a failed call keeps the documented lists.
    func loadMedicationLists() async {
        async let options: MedicationOptionsResponse? = try? apiClient.request(endpoint: .medicationOptions)
        let ingredients: ActiveIngredientsResponse? = try? await apiClient.request(endpoint: .activeIngredients)
        knownIngredients = ingredients?.activeIngredients ?? []
        if let options = await options, !options.data.forms.isEmpty, !options.data.routes.isEmpty {
            forms = options.data.forms
            routes = options.data.routes
        }
    }

    /// "Detectado del nombre · verifícalo": POST /products/parse-name's answer for `name`; offered, never filled
    /// until "Usar" (a fast typist is never overwritten).
    @Published var nameSuggestion: MedicationSuggestion?

    /// Debounced by the caller's `.task(id:)` (cancelled on every keystroke); quiet on failure.
    func suggestFromName(allowed: Bool) async {
        nameSuggestion = nil
        guard allowed, MedicationSuggestion.shouldParse(name: name, isMedication: isMedicationCategory,
                                                        cardEmpty: medicationInfo.isEmpty) else { return }
        do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
        let response: MedicationSuggestionResponse? = try? await apiClient.request(
            endpoint: .parseProductName, body: ["name": name.trimmingCharacters(in: .whitespacesAndNewlines)])
        guard !Task.isCancelled else { return }
        nameSuggestion = response?.data.suggestion
    }

    /// "Usar": fills the card's empty fields and marks them detected.
    func useNameSuggestion() {
        guard let nameSuggestion else { return }
        medicationInfo.apply(nameSuggestion, known: knownIngredients, forms: forms, routes: routes)
        self.nameSuggestion = nil
    }

    /// How the form started (e.g. with a scanned barcode): the baseline for
    /// "has the user entered anything?".
    private let start: ProductDraft

    init(prefillBarcode: String? = nil) {
        let prefill = prefillBarcode?.isEmpty == false ? prefillBarcode : nil
        start = ProductDraft(prefillBarcode: prefill)
        if let prefill {
            gtin = prefill
        }
    }

    /// Unsaved work the form protects (no swipe-to-dismiss, Cancelar asks).
    /// The photo lives in the view, so it's passed in.
    func hasChanges(hasPhoto: Bool) -> Bool {
        draft(hasPhoto: hasPhoto).hasChanges(from: start)
    }

    private func draft(hasPhoto: Bool) -> ProductDraft {
        var draft = ProductDraft()
        draft.name = name
        draft.sku = sku
        draft.gtin = gtin
        draft.description = description
        draft.sellingPrice = sellingPrice
        draft.costPrice = costPrice
        draft.initialStock = initialStock
        draft.syncToSquare = syncToSquare
        draft.soldAtAllLocations = soldAtAllLocations
        draft.supplierId = selectedSupplier?.id
        draft.hasPhoto = hasPhoto
        draft.categoryId = categoryId
        draft.hasMedicationInfo = !medicationInfo.isEmpty
        return draft
    }

    // MARK: - Computed Properties

    /// What Crear still needs, in form order (FarmaciaKit `ProductDraft.issues`):
    /// a name and a price; a quantity creates initial stock and then needs its cost.
    var issues: [ProductDraft.Issue] { draft(hasPhoto: false).issues }

    /// The bottom bar's "Falta: nombre · precio"; nil when ready.
    var missingLine: String? { draft(hasPhoto: false).missingLine }
    var syncNote: String { draft(hasPhoto: false).syncNote }
    /// The initial lot's value at cost, or "falta costo".
    var lotValue: String { draft(hasPhoto: false).lotValue }

    func locationNote(stores: [String], current: String?) -> String {
        draft(hasPhoto: false).locationNote(stores: stores, current: current)
    }

    // MARK: - Actions
    
    /// `info`: Información del producto when its card is shown. Its marca goes in the create; the rest is saved after
    /// it (`saveInfo`).
    func createProduct(locationId: String, image: UIImage? = nil, info: NewProductInfoDraft? = nil) async {
        isSubmitting = true
        let createsStock = draft(hasPhoto: false).createsInitialStock
        
        do {
            let request = CreateProductRequest(
                name: name.trimmingCharacters(in: .whitespaces),
                sku: sku.isEmpty ? nil : sku.trimmingCharacters(in: .whitespaces),
                gtin: gtin.trimmingCharacters(in: .whitespaces).isEmpty ? nil : gtin.trimmingCharacters(in: .whitespaces),
                description: description.isEmpty ? nil : description.trimmingCharacters(in: .whitespaces),
                sellingPrice: sellingPrice ?? 0,
                costPrice: createsStock ? costPrice : nil,
                initialStock: createsStock ? initialStock : nil,
                supplierId: createsStock ? selectedSupplier?.id : nil,
                locationId: locationId,
                syncToSquare: syncToSquare,
                soldAtAllLocations: soldAtAllLocations,
                batchNumber: batchNumber,
                expiryDate: expiryMonth?.firstDay(),
                clientRequestId: clientRequestId,
                categoryId: categoryId,
                medicationInfo: medicationInfo.body(categoryId: categoryId, in: tree, known: knownIngredients),
                brandName: info?.labName
            )
            
            let response: APIResponse<CreateProductResponse> = try await apiClient.request(
                endpoint: .createProduct,
                body: request
            )
            
            let data = try response.requireData()
            createdProduct = data.product
            // The product exists either way: a failed info save is reported, never undoes the create.
            let infoNote = await saveInfo(info, productId: data.product.id)
                ? "" : " No se guardó la información del producto (piezas, color, atributos): agrégala desde Editar."

            // Upload image if one was selected (resized to 1600px ceiling first)
            if let image = image, let imageData = image.jpegDataForUpload() {
                do {
                    let _: ImageUploadResponse = try await apiClient.uploadImage(
                        endpoint: .uploadProductImage(id: data.product.id),
                        imageData: imageData,
                        filename: "product_\(data.product.id).jpg"
                    )
                    // Report the product again with its image URL, so Productos'
                    // copy gets the thumbnail (it listed the photo-less one).
                    if let refreshed: ProductDetailResponse = try? await apiClient.request(
                        endpoint: .getProduct(id: data.product.id),
                        queryParams: ["locationId": locationId]
                    ) {
                        createdProduct = refreshed.data
                    }
                } catch {
                    Logger.app.error("Failed to upload product image: \(error)")
                    successMessage = "\"\(name)\" se creó, pero no se pudo subir la foto. Agrégala desde el producto." + infoNote
                    showSuccess = true
                    isSubmitting = false
                    return
                }
            }

            if syncToSquare && !data.squareSynced {
                successMessage = "\"\(name)\" se creó, pero no se pudo agregar a Square POS: por ahora solo existe en la app." + infoNote
                showSuccess = true
            } else if !infoNote.isEmpty {
                successMessage = "\"\(name)\" se creó." + infoNote
                showSuccess = true
            } else {
                isDone = true
            }
        } catch NetworkError.queuedForSync {
            // The queued replay carries this create's clientRequestId, so it
            // can't duplicate itself; creating the product again from a new
            // form would. No product id exists yet, so image upload can't run.
            // Productos reloads when the queue syncs, so the product shows up
            // by itself then (ProductsView, onChange of pendingCount).
            var message = "\"\(name)\" se creará cuando vuelva la conexión y aparecerá en la lista en ese momento. Evita crearlo de nuevo mientras tanto."
            // The photo waits on the device and uploads once the create syncs
            // (OfflinePhotoStore / OfflineQueueManager).
            if let image {
                if let jpeg = image.jpegDataForUpload(),
                   OfflinePhotoStore.save(jpeg, forRequest: clientRequestId) {
                    message += " La foto se sube al sincronizar."
                } else {
                    message += "\n\nLa foto no se pudo guardar: agrégala desde el producto cuando ya aparezca en la lista."
                }
            }
            // The info's PATCH and PUT are edits, which the queue never holds (OfflineReplay): the marca rides in
            // the create, the rest can't wait for it.
            if let info, info.update != nil || !info.attributes.isEmpty {
                message += "\n\nLa información del producto (piezas, color, atributos) no se guarda sin conexión: agrégala desde Editar cuando aparezca."
            }
            successMessage = "Sin conexión. " + message
            showSuccess = true
        } catch let error as NetworkError {
            errorMessage = error.errorDescription ?? "Error al crear producto"
            showError = true
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
        
        isSubmitting = false
    }

    /// After the create: PATCH medida / estéril / piezas, then PUT the attributes (owner calls, like Editar's).
    /// False when either failed; each is tried so one failure doesn't drop the other.
    private func saveInfo(_ info: NewProductInfoDraft?, productId: String) async -> Bool {
        guard let info else { return true }
        var saved = true
        if let update = info.update {
            do {
                try await apiClient.requestVoid(endpoint: .updateProduct(id: productId), body: update)
            } catch {
                saved = false
            }
        }
        if !info.attributes.isEmpty {
            do {
                let _: ProductAttributesResponse = try await apiClient.request(
                    endpoint: .setProductAttributes(id: productId), body: ProductAttributesRequest(attributes: info.attributes))
            } catch {
                saved = false
            }
        }
        return saved
    }
}
