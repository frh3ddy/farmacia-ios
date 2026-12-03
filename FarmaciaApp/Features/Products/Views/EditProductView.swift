import SwiftUI
import FarmaciaKit

// MARK: - Editar producto (S38 #21, owner only)
//
// Board: farmacia-design boards/Editar.dc.html; plan: tasks/editar-producto-epic.md.
// PATCH /products/:id gets only what changed (ProductEditDraft); Precio opens Editar
// precio, Pausar venta opens Pausar, Archivar asks first. Each change goes back to
// the detail through `onChange`, which refreshes the product and the cache.

struct EditProductView: View {
    enum Change {
        /// Name, category, SKU, code or description saved: the detail re-fetches.
        case saved
        /// Precio or Pausar answered the updated row.
        case updated(Product)
        case archived
    }

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss

    let onChange: (Change) -> Void

    @State private var product: Product
    @State private var draft: ProductEditDraft
    @State private var tree: CategoryTree?
    @State private var categoriesFailed = false
    @State private var categoryPick = ""
    @State private var subcategoryPick = ""
    @State private var sheet: EditProductSheet?
    @State private var isSubmitting = false
    @State private var confirmsArchive = false
    /// A refused save or archive, in an alert: the archive button sits at the bottom.
    @State private var failure: (title: String, message: String)?
    @State private var showsFailure = false

    @FocusState private var focusedField: EditProductField?

    init(product: Product, onChange: @escaping (Change) -> Void) {
        self.onChange = onChange
        _product = State(initialValue: product)
        _draft = State(initialValue: ProductEditDraft(name: product.name, description: product.squareDescription,
                                                      categoryId: product.categoryId, sku: product.sku,
                                                      gtin: product.gtin))
    }

    private var canEditPrice: Bool {
        PriceEditing.canEdit(isOwner: authManager.isOwner, isManager: authManager.isManager,
                             tracksInventory: product.tracksInventory)
    }

    private var canPause: Bool {
        PauseForm.action(alert: product.stockAlert, isManager: authManager.isManager,
                         tracksInventory: product.tracksInventory,
                         soldOnlyAtLocationId: product.soldOnlyAtLocationId,
                         currentLocationId: authManager.currentLocation?.id) == .pause
    }

    private var soldAt: String {
        guard let id = product.soldOnlyAtLocationId else { return "Todas las sucursales" }
        return authManager.availableLocations.first { $0.id == id }?.name ?? "Una sucursal"
    }

    var body: some View {
        NavigationStack {
            Form {
                nameSection
                categorySection

                Section {
                    TextField("Escanear o escribir", text: $draft.gtin)
                        .keyboardType(.numberPad)
                        .formField(.gtin, focus: $focusedField)
                    if let gtinError = draft.gtinError {
                        StatusLabel(gtinError, tone: .critical)
                    }
                } header: {
                    Text("Código de barras")
                } footer: {
                    Text("Square recibe este código.")
                }

                Section("SKU") {
                    TextField("SKU", text: $draft.sku)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .formField(.sku, focus: $focusedField)
                }

                priceSection

                Section("Descripción · opcional") {
                    TextField("Uso, indicaciones o notas para el mostrador", text: $draft.description, axis: .vertical)
                        .formField(.description, focus: $focusedField)
                }

                if canPause {
                    Section {
                        Button { sheet = .pause } label: {
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Text("Pausar venta")
                                Text("Deja de alertar en \(authManager.currentLocation?.name ?? "esta sucursal") hasta que recibas inventario")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    Button("Archivar producto", role: .destructive) { confirmsArchive = true }
                        .frame(maxWidth: .infinity)
                        .confirmationDialog("¿Archivar \(product.displayName)?", isPresented: $confirmsArchive,
                                            titleVisibility: .visible) {
                            Button("Archivar", role: .destructive) { Task { await archive() } }
                        } message: {
                            Text("Sale de la lista, la búsqueda y Square. Su historial se queda; puedes desarchivarlo desde Productos › Archivados.")
                        }
                }
            }
            .disabled(isSubmitting)
            .navigationTitle("Editar producto")
            .navigationBarTitleDisplayMode(.inline)
            .formKeyboard(focus: $focusedField, order: FocusOrder([.name, .gtin, .sku, .description]))
            .interactiveDismissDisabled(isSubmitting || draft.isDirty)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSubmitting {
                        ProgressView()
                            .accessibilityLabel("Guardando")
                    } else {
                        Button("Guardar") { Task { await save() } }
                            .disabled(!draft.canSave)
                    }
                }
            }
            .alert(failure?.title ?? "", isPresented: $showsFailure) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure?.message ?? "")
            }
            .task { await loadCategories() }
            .onChange(of: categoryPick) { _, category in
                // A new category starts without a subcategory.
                if tree?.selection(for: draft.categoryId).category != category {
                    subcategoryPick = ""
                    draft.categoryId = category
                }
            }
            .onChange(of: subcategoryPick) { _, sub in
                if !sub.isEmpty || draft.categoryId != categoryPick {
                    draft.categoryId = sub.isEmpty ? categoryPick : sub
                }
            }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .price:
                    EditPriceView(product: product) { updated in
                        product = updated
                        onChange(.updated(updated))
                    }
                case .pause:
                    PauseProductView(product: product) { updated in
                        product = updated
                        onChange(.updated(updated))
                    }
                }
            }
        }
    }

    // MARK: - Sections

    private var nameSection: some View {
        Section {
            TextField("Nombre", text: $draft.name, axis: .vertical)
                .formField(.name, focus: $focusedField)
                .disabled(draft.useGeneratedName)
                .foregroundStyle(draft.useGeneratedName ? .secondary : .primary)
            if !draft.useGeneratedName, let hint = ProductName.lengthHint(draft.name) {
                Text(hint.text)
                    .font(.caption)
                    .foregroundStyle(hint.tone.color)
            }
            if product.medicationDefinitionId != nil {
                Toggle("Usar nombre generado", isOn: $draft.useGeneratedName)
            }
        } header: {
            Text("Nombre")
        } footer: {
            if draft.useGeneratedName {
                Text("Al guardar, el nombre se arma con el principio activo y la forma.")
            }
        }
    }

    @ViewBuilder
    private var categorySection: some View {
        Section("Clasificación") {
            if let tree {
                Picker("Categoría", selection: $categoryPick) {
                    Text("Sin categoría").tag("")
                    ForEach(tree.categories) { Text($0.name).tag($0.id) }
                }
                let subs = tree.subcategories(of: categoryPick)
                if !subs.isEmpty {
                    Picker("Subcategoría", selection: $subcategoryPick) {
                        Text("Elegir").tag("")
                        ForEach(subs) { Text($0.name).tag($0.id) }
                    }
                }
            } else if categoriesFailed {
                LabeledContent("Categoría", value: product.category?.name ?? "Sin categoría")
                StatusLabel("No se pudieron cargar las categorías", tone: .caution)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var priceSection: some View {
        Section("Precio y costo") {
            if canEditPrice {
                Button { sheet = .price } label: {
                    LabeledContent("Precio", value: product.formattedPrice ?? "Sin precio")
                }
                .foregroundStyle(.primary)
            } else {
                LabeledContent("Precio", value: product.formattedPrice ?? "Sin precio")
            }
            LabeledContent {
                Text(product.formattedCost ?? "Sin costo")
            } label: {
                Text("Costo vigente")
                Text("se corrige desde su recepción")
            }
            LabeledContent("Se vende en", value: soldAt)
            LabeledContent("Square") {
                if product.hasSquareSync == true {
                    if let synced = product.squareDataSyncedAt {
                        Text("Sincronizado · \(synced, format: .relative(presentation: .named))")
                    } else {
                        Text("Sincronizado")
                    }
                } else {
                    Text("No está en Square")
                }
            }
        }
    }

    // MARK: - Actions

    private func loadCategories() async {
        do {
            let response: ProductCategoriesResponse = try await APIClient.shared.request(endpoint: .productCategories)
            let tree = CategoryTree(response.categories)
            let selection = tree.selection(for: draft.categoryId)
            self.tree = tree
            categoryPick = selection.category ?? ""
            subcategoryPick = selection.subcategory ?? ""
        } catch {
            if !NetworkError.isCancellation(error) { categoriesFailed = true }
        }
    }

    private func save() async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await APIClient.shared.requestVoid(endpoint: .updateProduct(id: product.id), body: draft.body)
            onChange(.saved)
            dismiss()
        } catch {
            fail("No se pudo guardar", error)
        }
    }

    private func archive() async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await APIClient.shared.requestVoid(endpoint: .archiveProduct(id: product.id))
            onChange(.archived)
            dismiss()
        } catch {
            fail("No se pudo archivar", error)
        }
    }

    private func fail(_ title: String, _ error: Error) {
        guard !NetworkError.isCancellation(error) else { return }
        failure = (title, ProductEditDraft.message(for: error))
        showsFailure = true
    }
}

private enum EditProductSheet: String, Identifiable {
    case price, pause
    var id: String { rawValue }
}

private enum EditProductField: Hashable { case name, gtin, sku, description }
