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
        /// Fusionar: the other product (merged away) and the units that came to this one.
        case merged(id: String, units: Int)
        /// Archive refused with stock: "Contar existencias" (Editar is closing).
        case countStock
        /// Vinculado a un medicamento, or the link quitado (7a): the detail re-fetches and shows the toast.
        case medicationLink(toast: String)
    }

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss

    let onChange: (Change) -> Void

    @State private var product: Product
    @State private var draft: ProductEditDraft
    @State private var tree: CategoryTree?
    @State private var infoExpanded = true
    @State private var categoriesFailed = false
    @State private var categoryPick = ""
    @State private var subcategoryPick = ""
    @State private var sheet: EditProductSheet?
    /// Códigos de barras (GET /products/:id/barcodes); nil until loaded.
    @State private var codes: BarcodeEditDraft?
    @State private var codesFailed = false
    @State private var isAddingCode = false
    @State private var newCodeText = ""
    /// Otros atributos (6c, not for a medication), from the detail GET; nil when it didn't send them, so a PUT never
    /// wipes a list that wasn't loaded.
    @State private var attributes: AttributeEditDraft?
    /// GET /products/attribute-keys (template first), for the suggestion chips.
    @State private var attributeKeys: [String] = []
    @State private var isSubmitting = false
    /// What the archive sheet ended with; Editar closes once that sheet is gone.
    @State private var archiveOutcome: ArchiveProductSheet.Outcome?
    /// Set when a merge went through; Editar closes once that sheet is gone.
    @State private var mergeOutcome: (id: String, units: Int)?
    /// Set when a link went through; Editar closes once that sheet is gone.
    @State private var linked = false
    @State private var confirmsUnlink = false
    /// A refused save, in an alert.
    @State private var failure: (title: String, message: String)?
    @State private var showsFailure = false

    @FocusState private var focusedField: EditProductField?

    init(product: Product, onChange: @escaping (Change) -> Void) {
        self.onChange = onChange
        _product = State(initialValue: product)
        _draft = State(initialValue: ProductEditDraft(name: product.name, description: product.squareDescription,
                                                      categoryId: product.categoryId, sku: product.sku,
                                                      gtin: product.gtin, info: product.editInfo,
                                                      supportsInfo: product.medicationDefinitionId == nil,
                                                      medication: product.editMedication))
        _attributes = State(initialValue: product.medicationDefinitionId == nil
                            ? product.attributes.map(AttributeEditDraft.init) : nil)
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

                infoSection
                attributesSection
                medicationSection
                medicationLinkSection
                categorySection

                EditBarcodesSection(productId: product.id, draft: $codes, failed: codesFailed,
                                    isAdding: $isAddingCode, typed: $newCodeText,
                                    onScan: { sheet = .scanCode },
                                    onMerge: { sheet = .merge(MergeTarget(id: $0.id, name: $0.name)) })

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
                    Button("Fusionar productos") { sheet = .merge(nil) }
                } footer: {
                    Text("Une un producto duplicado con este: el otro se archiva y todo lo suyo pasa aquí.")
                }

                Section {
                    Button("Archivar producto", role: .destructive) { sheet = .archive }
                        .frame(maxWidth: .infinity)
                }
            }
            .disabled(isSubmitting)
            .navigationTitle("Editar producto")
            .navigationBarTitleDisplayMode(.inline)
            .formKeyboard(focus: $focusedField, order: FocusOrder([.name, .sku, .description]))
            .interactiveDismissDisabled(isSubmitting || hasEdits)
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
                            .disabled(!draft.canSave(codes: codes, attributes: attributes))
                    }
                }
            }
            .alert(failure?.title ?? "", isPresented: $showsFailure) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure?.message ?? "")
            }
            .task { await loadCategories() }
            .task { await loadCodes() }
            .task(id: draft.categoryId) { await loadAttributeKeys() }
            .onChange(of: categoryPick) { old, category in
                // "+ Nueva categoría" is a picker row: keep the old pick and ask for the name.
                if category == Self.newCategoryTag {
                    categoryPick = old
                    sheet = .newCategory(parent: nil)
                    return
                }
                // A new category starts without a subcategory.
                if tree?.selection(for: draft.categoryId).category != category {
                    subcategoryPick = ""
                    draft.categoryId = category
                }
            }
            .onChange(of: subcategoryPick) { old, sub in
                if sub == Self.newCategoryTag {
                    subcategoryPick = old
                    sheet = .newCategory(parent: categoryPick)
                    return
                }
                if !sub.isEmpty || draft.categoryId != categoryPick {
                    draft.categoryId = sub.isEmpty ? categoryPick : sub
                }
            }
            .confirmationDialog("¿Quitar el vínculo con el medicamento?", isPresented: $confirmsUnlink,
                                titleVisibility: .visible) {
                Button("Quitar vínculo", role: .destructive) { Task { await unlinkMedication() } }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("El producto se queda con su nombre, su categoría y su presentación; también se desmarcan receta y controlado. Los datos del medicamento no se borran: otros productos pueden usarlos.")
            }
            .sheet(item: $sheet, onDismiss: {
                if linked {
                    onChange(.medicationLink(toast: MedicationLink.linkedToast))
                    dismiss()
                    return
                }
                if let merged = mergeOutcome {
                    onChange(.merged(id: merged.id, units: merged.units))
                    dismiss()
                    return
                }
                switch archiveOutcome {
                case .archived: onChange(.archived); dismiss()
                case .count: onChange(.countStock); dismiss()
                case nil: break
                }
            }) { sheet in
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
                case .archive:
                    ArchiveProductSheet(product: product) { archiveOutcome = $0 }
                case .scanCode:
                    codeScanner
                case .linkMedication:
                    MedicationLinkSheet(product: product) { linked = true }
                case .merge(let target):
                    MergeProductsSheet(kept: product, preset: target) { mergedId, units in
                        mergeOutcome = (mergedId, units)
                    }
                case .newCategory(let parentId):
                    NewCategorySheet(parent: parentId.flatMap { id in tree?.categories.first { $0.id == id } }) { created in
                        tree = tree?.adding(created)
                        if created.parentId == nil {
                            categoryPick = created.id
                        } else {
                            subcategoryPick = created.id
                        }
                    }
                }
            }
        }
    }

    // MARK: - Sections

    private var nameSection: some View {
        Section {
            if draft.allowsParts {
                Picker("Nombre", selection: Binding(get: { draft.info.nameMode }, set: { draft.selectNameMode($0) })) {
                    Text("Completo").tag(NameMode.whole)
                    Text("Por partes").tag(NameMode.parts)
                }
                .pickerStyle(.segmented)
            }
            if draft.allowsParts && draft.info.nameMode == .parts {
                TextField("Nombre base: Gasa, Cepillo dental…", text: $draft.info.baseName, axis: .vertical)
                    .formField(.name, focus: $focusedField)
            } else {
                TextField("Nombre", text: $draft.name, axis: .vertical)
                    .formField(.name, focus: $focusedField)
                    .disabled(draft.useGeneratedName)
                    .foregroundStyle(draft.useGeneratedName ? .secondary : .primary)
                if !draft.useGeneratedName, let hint = ProductName.lengthHint(draft.name) {
                    Text(hint.text)
                        .font(.caption)
                        .foregroundStyle(hint.tone.color)
                }
            }
            if product.medicationDefinitionId != nil {
                Toggle("Usar nombre generado", isOn: $draft.useGeneratedName)
            }
        } header: {
            Text("Nombre")
        } footer: {
            if draft.useGeneratedName {
                Text("Al guardar, el nombre se arma con el principio activo y la forma.")
            } else if draft.allowsParts && draft.info.nameMode == .parts {
                Text("Sin medida ni presentación: se agregan solas")
            } else if draft.allowsParts {
                Text("Así sale en la app, en Square y en el ticket")
            }
        }
    }

    private func infoChip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 44)
                .background(on ? Color.ds.ink : Color.ds.line2, in: .rect(cornerRadius: 8.5))
                .foregroundStyle(on ? Color.ds.paper : Color.ds.ink2)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Información del producto (marca, medida, estéril, piezas) and, in Por partes, which of them go in the name.
    /// Not for medications: their data stays as created.
    @ViewBuilder
    private var infoSection: some View {
        if draft.supportsInfo {
            Section {
                DisclosureGroup(isExpanded: $infoExpanded) {
                    LabeledContent("Marca") {
                        TextField("Opcional", text: $draft.info.brandName)
                            .textInputAutocapitalization(.words)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Medida") {
                        TextField("10 × 10 cm", text: $draft.info.size)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Estéril") {
                        HStack(spacing: DS.Spacing.xs) {
                            infoChip("Sí", on: draft.info.isSterile) { draft.info.isSterile = true }
                            infoChip("No", on: !draft.info.isSterile) { draft.info.isSterile = false }
                        }
                    }
                    LabeledContent("Piezas") {
                        TextField("Opcional", text: $draft.piecesText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack(spacing: DS.Spacing.xs) {
                        ForEach([1, 2, 3, 4], id: \.self) { n in
                            infoChip("\(n)", on: draft.hasPieces(n)) { draft.piecesText = String(n) }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Piezas, opciones rápidas")
                    if let error = draft.piecesError {
                        Text(error).font(.caption).foregroundStyle(Color.ds.out)
                    }
                } label: {
                    HStack {
                        Text("Información del producto")
                        Spacer()
                        if draft.piecesError != nil {
                            Text("REVISAR").font(.caption2.weight(.bold)).foregroundStyle(Color.ds.out)
                        } else if let gap = draft.infoGapLabel {
                            Text(gap).font(.caption2.weight(.bold)).foregroundStyle(Color.ds.out)
                        }
                    }
                }
            }
            if draft.info.nameMode == .parts {
                Section {
                    LabeledContent("Así se ve", value: draft.builtName.isEmpty ? "Sin nombre" : draft.builtName)
                    FlowLayout(spacing: DS.Spacing.xs) {
                        ForEach(NamePart.allCases, id: \.self) { part in
                            let on = draft.info.nameParts.contains(part)
                            Button {
                                if on { draft.info.nameParts.remove(part) } else { draft.info.nameParts.insert(part) }
                            } label: {
                                Text((on ? "✓ " : "") + part.label)
                                    .font(.footnote.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(on ? Color.ds.ink : Color.ds.line2, in: .rect(cornerRadius: 8.5))
                                    .foregroundStyle(on ? Color.ds.paper : Color.ds.ink2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text("En Square y el ticket")
                } footer: {
                    Text("Incluir en este nombre. Al guardar, el nombre se arma con la base y las partes elegidas.")
                }
            }
        }
    }

    /// Otros atributos (6c): free name/value rows, Agregar atributo and up to 4 suggestion chips. Not for medications
    /// (the board has no attributes on a medication category).
    @ViewBuilder
    private var attributesSection: some View {
        if draft.supportsInfo {
            Section("Otros atributos") {
                if let attributes = Binding($attributes) {
                    ForEach(attributes.rows) { $row in
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            HStack(spacing: DS.Spacing.xs) {
                                TextField("Atributo", text: $row.key)
                                    .font(.subheadline.weight(.semibold))
                                    .textInputAutocapitalization(.sentences)
                                    .accessibilityLabel("Nombre del atributo")
                                TextField("Valor", text: $row.value)
                                    .accessibilityLabel(row.key.isEmpty ? "Valor" : "Valor de \(row.key)")
                                Button(row.key.isEmpty ? "Quitar atributo" : "Quitar \(row.key)", systemImage: "xmark") {
                                    attributes.wrappedValue.remove(id: row.id)
                                }
                                .labelStyle(.iconOnly)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(.rect)
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            }
                            if let error = attributes.wrappedValue.error(for: row) {
                                Text(error).font(.caption).foregroundStyle(Color.ds.out)
                            }
                        }
                    }
                    if attributes.wrappedValue.canAdd {
                        Button {
                            attributes.wrappedValue.add()
                        } label: {
                            Label("Agregar atributo", systemImage: "plus")
                        }
                        let suggestions = attributes.wrappedValue.suggestions(attributeKeys)
                        if !suggestions.isEmpty {
                            FlowLayout(spacing: DS.Spacing.xs) {
                                ForEach(suggestions, id: \.self) { key in
                                    Button {
                                        attributes.wrappedValue.add(key: key)
                                    } label: {
                                        Text("+ \(key)")
                                            .font(.footnote.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .frame(minHeight: 32)
                                            .overlay(Capsule().strokeBorder(Color.ds.line))
                                            .foregroundStyle(Color.ds.ink2)
                                            .padding(.vertical, 6)
                                            .contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Agregar atributo \(key)")
                                }
                            }
                        }
                    }
                } else {
                    StatusLabel("No se pudieron cargar los atributos", tone: .caution)
                }
            }
        }
    }

    /// A medication's own presentación, receta and controlado (6b). The shared definition (principio activo,
    /// forma, vía) isn't edited here.
    @ViewBuilder
    private var medicationSection: some View {
        if let medication = Binding($draft.medication) {
            Section {
                LabeledContent("Presentación") {
                    // No manual one: the placeholder is the derived presentación the API shows.
                    TextField(product.manualPresentation == nil ? (product.presentation ?? "Automática") : "Automática",
                              text: medication.presentation)
                        .multilineTextAlignment(.trailing)
                }
                Toggle("Requiere receta", isOn: medication.requiresPrescription)
                Toggle("Controlado", isOn: medication.isControlled)
            } header: {
                Text("Información del medicamento")
            } footer: {
                Text("Vacía, la presentación se arma sola con la forma y el contenido.")
            }
        }
    }

    /// Vincular a un medicamento (7a) for a product with no definition; Quitar vínculo for a medication. Both close
    /// Editar, so they wait until the typed edits are saved or dropped.
    private var medicationLinkSection: some View {
        Section {
            if product.medicationDefinitionId == nil {
                Button("Vincular a un medicamento") { sheet = .linkMedication }
            } else {
                Button("Quitar vínculo con el medicamento", role: .destructive) { confirmsUnlink = true }
            }
        } footer: {
            if hasEdits {
                Text("Guarda o descarta tus cambios antes.")
            } else if product.medicationDefinitionId == nil {
                Text("Para un medicamento que quedó sin principio activo, forma ni vía.")
            }
        }
        .disabled(hasEdits)
    }

    private var hasEdits: Bool {
        draft.isDirty || codes?.isDirty == true || attributes?.isDirty == true
    }

    @ViewBuilder
    private var categorySection: some View {
        Section("Clasificación") {
            if let tree {
                Picker("Categoría", selection: $categoryPick) {
                    Text("Sin categoría").tag("")
                    ForEach(tree.categories) { Text($0.name).tag($0.id) }
                    Text("+ Nueva categoría").tag(Self.newCategoryTag)
                }
                if !categoryPick.isEmpty {
                    Picker("Subcategoría", selection: $subcategoryPick) {
                        Text("Elegir").tag("")
                        ForEach(tree.subcategories(of: categoryPick)) { Text($0.name).tag($0.id) }
                        Text("+ Nueva subcategoría").tag(Self.newCategoryTag)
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

    private static let newCategoryTag = "__new"

    private var codeScanner: some View {
        NavigationStack {
            ProductBarcodeScanner(simulatedData: ScanFlowSheet.simulatedCode) { result in
                sheet = nil
                if case .success(let code) = result {
                    newCodeText = code
                    isAddingCode = true
                }
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("Escanear código")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { sheet = nil }
                }
            }
        }
    }

    // MARK: - Actions

    private func loadCodes() async {
        do {
            let response: ProductBarcodesResponse = try await APIClient.shared.request(endpoint: .productBarcodes(id: product.id))
            codes = BarcodeEditDraft(response.data)
        } catch {
            if !NetworkError.isCancellation(error) { codesFailed = true }
        }
    }

    /// The chips; quiet on failure (typing a name still works). `categoryId` only when there is one: the
    /// picker's ids exist, and an unknown one is a 404.
    private func loadAttributeKeys() async {
        guard attributes != nil else { return }
        do {
            let response: AttributeKeysResponse = try await APIClient.shared.request(
                endpoint: .productAttributeKeys, queryParams: draft.categoryId.isEmpty ? nil : ["categoryId": draft.categoryId])
            attributeKeys = response.data.keys.map(\.key)
        } catch {
            if !NetworkError.isCancellation(error) { attributeKeys = [] }
        }
    }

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

    /// PATCH what changed, then PUT the codes when they changed (a new main code goes
    /// to Square first: 502 and nothing changes), then PUT the attributes when they changed (the whole list).
    /// A failed step leaves the drafts as typed, so Guardar can be tapped again. Either way the detail re-fetches.
    private func save() async {
        isSubmitting = true
        defer { isSubmitting = false }
        var saved = false
        do {
            if draft.isDirty {
                try await APIClient.shared.requestVoid(endpoint: .updateProduct(id: product.id), body: draft.body)
                draft.markSaved()
                saved = true
            }
            if let codes, codes.isDirty {
                let response: ProductBarcodesResponse = try await APIClient.shared.request(
                    endpoint: .setProductBarcodes(id: product.id), body: codes.body)
                self.codes = BarcodeEditDraft(response.data)
                ProductCacheManager.shared.setExtraCodes(response.data.rowCodes, main: response.data.main?.code, productId: product.id)
                saved = true
            }
            if let attributes, attributes.isDirty {
                let response: ProductAttributesResponse = try await APIClient.shared.request(
                    endpoint: .setProductAttributes(id: product.id), body: attributes.body)
                self.attributes = AttributeEditDraft(response.data.attributes)
                saved = true
            }
            onChange(.saved)
            dismiss()
        } catch {
            if saved { onChange(.saved) }
            fail("No se pudo guardar", error)
        }
    }

    /// DELETE /products/:id/medication. NOT_A_MEDICATION means it is already unlinked: same as success.
    private func unlinkMedication() async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await APIClient.shared.requestVoid(endpoint: .unlinkMedication(id: product.id))
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            if let message = MedicationLink.failure(unlinking: error) {
                failure = ("No se pudo quitar el vínculo", message)
                showsFailure = true
                return
            }
        }
        onChange(.medicationLink(toast: MedicationLink.unlinkedToast))
        dismiss()
    }

    private func fail(_ title: String, _ error: Error) {
        guard !NetworkError.isCancellation(error) else { return }
        failure = (title, ProductEditDraft.message(for: error))
        showsFailure = true
    }
}

private enum EditProductSheet: Identifiable {
    case price, pause, archive, scanCode, linkMedication
    /// Fusionar productos: the duplicate when it comes from a taken code, else nil (pick one).
    case merge(MergeTarget?)
    /// "+ Nueva categoría" (no parent) or "+ Nueva subcategoría" (the category's id).
    case newCategory(parent: String?)

    var id: String {
        switch self {
        case .price: "price"
        case .pause: "pause"
        case .archive: "archive"
        case .scanCode: "scan-code"
        case .linkMedication: "link-medication"
        case .merge: "merge"
        case .newCategory(let parent): "new-category-\(parent ?? "")"
        }
    }
}

private enum EditProductField: Hashable { case name, sku, description }

// MARK: - Nueva categoría / subcategoría

/// POST /products/categories `{ name, parentId? }`; the API's Spanish on 400/404/409
/// ("Ya existe esa categoría").
private struct NewCategorySheet: View {
    @Environment(\.dismiss) private var dismiss

    let parent: ProductCategory?
    let onCreated: (ProductCategory) -> Void

    @State private var name = ""
    @State private var isSaving = false
    @State private var failure: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre", text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { Task { await save() } }
                    if let failure {
                        StatusLabel(failure, tone: .critical)
                    }
                } footer: {
                    if let parent { Text("Dentro de \(parent.name)") }
                }
            }
            .navigationTitle(parent == nil ? "Nueva categoría" : "Nueva subcategoría")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView().accessibilityLabel("Guardando")
                    } else {
                        Button("Agregar") { Task { await save() } }
                            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled(isSaving)
    }

    private func save() async {
        let request = CreateCategoryRequest(name: name, parentId: parent?.id)
        guard !isSaving, !request.name.isEmpty else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let response: CreateCategoryResponse = try await APIClient.shared.request(endpoint: .createCategory, body: request)
            onCreated(response.data.category)
            dismiss()
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            failure = ProductEditDraft.message(for: error)
        }
    }
}
