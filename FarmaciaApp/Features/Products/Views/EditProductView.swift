import SwiftUI
import FarmaciaKit

// MARK: - Editar producto (S38 #21, owner only)
//
// Board: docs/design/boards/Editar.dc.html, on Nuevo producto's cards (paper canvas, full screen, Cancelar pill,
// ink Guardar bar): Nombre (+ the wand that fills a generated name, a preview the owner still saves) →
// Clasificación → Información del medicamento (medication category or linked) or Información del producto →
// Códigos de barras → SKU + Descripción → Precio y costo (Precio editable under Editar precio's rules; Costo stays
// read-only, corrected from its receiving) → Sucursales y Square (read-only) → Pausar / Fusionar / Archivar.
// What Guardar sends, in which order, and what blocks it: FarmaciaKit `EditProductSave`. Each change goes back to
// the detail through `onChange`, which refreshes the product and the cache.

struct EditProductView: View {
    enum Change {
        /// Something saved (Precio too: its answer lacks the medication and attributes): the detail re-fetches.
        case saved
        /// Pausar answered the updated row.
        case updated(Product)
        case archived
        /// Fusionar: the other product (merged away) and the units that came to this one.
        case merged(id: String, units: Int)
        /// Archive refused with stock: "Contar existencias" (Editar is closing).
        case countStock
    }

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let onChange: (Change) -> Void

    @State private var product: Product
    @State private var draft: ProductEditDraft
    @State private var tree: CategoryTree?
    @State private var categoriesFailed = false
    @State private var categoryPick = ""
    @State private var subcategoryPick = ""
    @State private var sheet: EditProductSheet?
    @State private var newCategoryParent: ProductCategory?
    /// Códigos de barras (GET /products/:id/barcodes); nil until loaded.
    @State private var codes: BarcodeEditDraft?
    @State private var codesFailed = false
    @State private var isAddingCode = false
    @State private var newCodeText = ""
    /// Información del producto; nil until the categories answered (its fields follow the category's name).
    @State private var productInfo: NewProductInfoDraft?
    @State private var productInfoExpanded = true
    /// GET /products/attribute-keys (template first), for the card's chips.
    @State private var attributeKeys: [String] = []
    /// Información del medicamento as loaded, and as edited.
    @State private var medicationOriginal: MedicationInfoDraft
    @State private var medication: MedicationInfoDraft
    @State private var medicationExpanded = true
    @State private var forms = MedicationLabels.forms
    @State private var routes = MedicationLabels.routes
    @State private var knownIngredients: [ActiveIngredient] = []
    /// "Detectar del nombre" (owner, unlinked): running, and what it said when it filled nothing.
    @State private var isDetecting = false
    @State private var detectNote: String?
    /// The match found another definition for the card: "Ya existe" + "Usar el existente".
    @State private var existing: MedicationDefinitionSummary?
    /// Precio (Editar precio's rules) and its two switches.
    @State private var price: Double?
    /// The price on the server (Precio saved and a later step failed: not sent again).
    @State private var currentPrice: Double?
    @State private var everyStore = true
    @State private var syncToSquare = true
    @State private var availabilityExpanded = false
    @State private var isSubmitting = false
    @State private var attempts = 0
    @State private var confirmsDiscard = false
    /// What the archive sheet ended with; Editar closes once that sheet is gone.
    @State private var archiveOutcome: ArchiveProductSheet.Outcome?
    /// Set when a merge went through; Editar closes once that sheet is gone.
    @State private var mergeOutcome: (id: String, units: Int)?
    /// A refused save, in an alert.
    @State private var failure: (title: String, message: String)?
    @State private var showsFailure = false

    private enum Field: Hashable {
        case name, price, sku, description
        case medication(MedicationInfoDraft.Field)
        case info(NewProductInfoDraft.Field)
    }
    @FocusState private var focusedField: Field?

    init(product: Product, onChange: @escaping (Change) -> Void) {
        self.onChange = onChange
        _product = State(initialValue: product)
        _draft = State(initialValue: ProductEditDraft(name: product.name, description: product.squareDescription,
                                                      categoryId: product.categoryId, sku: product.sku,
                                                      gtin: product.gtin, info: product.editInfo,
                                                      supportsInfo: product.medicationDefinitionId == nil,
                                                      medication: product.editMedication))
        let card = Self.medicationCard(product)
        _medicationOriginal = State(initialValue: card)
        _medication = State(initialValue: card)
        _price = State(initialValue: product.sellingPrice)
        _currentPrice = State(initialValue: product.sellingPrice)
    }

    /// The card as the product has it: its definition, manual presentación (not the derived one), lab and aliases.
    private static func medicationCard(_ product: Product) -> MedicationInfoDraft {
        MedicationInfoDraft(loading: product.medicationDefinition, presentation: product.manualPresentation,
                            labName: product.laboratory?.name, aliases: product.searchAliases)
    }

    // MARK: - Rules

    private var isLinked: Bool { product.medicationDefinitionId != nil }

    /// Both cards wait for the categories (or their failure): which one shows depends on them.
    private var categoriesSettled: Bool { tree != nil || categoriesFailed }

    /// A medication category (as Nuevo producto), or a product already linked to a definition.
    private var showsMedicationCard: Bool {
        categoriesSettled && (isLinked || tree?.isMedication(draft.categoryId.isEmpty ? nil : draft.categoryId) == true)
    }

    private var showsProductInfoCard: Bool { categoriesSettled && !showsMedicationCard && productInfo != nil }

    private var canEditPrice: Bool {
        PriceEditing.canEdit(isOwner: authManager.isOwner, isManager: authManager.isManager,
                             tracksInventory: product.tracksInventory)
    }

    /// Owner, and a product sold at more than one store: "Aplicar en todas las sucursales" shows, starting on.
    private var canChooseStores: Bool {
        PriceEditing.appliesToAllLocations(isOwner: authManager.isOwner, soldOnlyAtLocationId: product.soldOnlyAtLocationId)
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

    private var plan: EditProductSave {
        EditProductSave(draft: draft, info: showsProductInfoCard ? productInfo : nil, attributes: product.attributes,
                        card: showsMedicationCard ? medication : nil, originalCard: medicationOriginal, linked: isLinked,
                        price: price, currentPrice: currentPrice, canEditPrice: canEditPrice,
                        codesDirty: codes?.isDirty == true, known: knownIngredients)
    }

    /// The wand's name: the medication's (the server's while the card is untouched), else the base name or the
    /// current name with the info card's marca, medida, estéril and piezas.
    private var generatedName: String? {
        if showsMedicationCard {
            return GeneratedName.medication(original: medicationOriginal, edited: medication,
                                            server: product.generatedName, known: knownIngredients)
        }
        let info = (productInfo.map(draft.applying) ?? draft).info
        let base = product.baseName.flatMap { $0.isEmpty ? nil : $0 } ?? product.name
        let name = GeneratedName.product(base: base, info: info)
        return name.isEmpty ? nil : name
    }

    /// The board's order, top to bottom.
    private var focusOrder: FocusOrder<Field> {
        FocusOrder([.name]
            + (showsMedicationCard && medicationExpanded ? medication.fieldOrder.map(Field.medication) : [])
            + (showsProductInfoCard && productInfoExpanded ? (productInfo?.fieldOrder ?? []).map(Field.info) : [])
            + [.sku, .description] + (canEditPrice ? [.price] : []))
    }

    /// Side by side; stacked at accessibility text sizes.
    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
    }

    // MARK: - Body

    var body: some View {
        let plan = plan
        return NavigationStack {
            ScrollView {
                VStack(spacing: DS.Space.rowGap) {
                    nameCard
                    SectionHeader("Clasificación")
                        .padding(.top, -DS.Space.s1)
                    categoryCard
                    if showsMedicationCard || showsProductInfoCard {
                        SectionHeader("Información")
                    }
                    if showsMedicationCard {
                        MedicationInfoCard(draft: $medication, isExpanded: $medicationExpanded, forms: forms, routes: routes,
                                           footer: medicationFooter(plan), focus: $focusedField, field: Field.medication,
                                           detection: canDetect
                                               ? .detect(isRunning: isDetecting, note: detectNote) { Task { await detect() } }
                                               : nil)
                        if let existing { existingBanner(existing) }
                        if draft.medication != nil { prescriptionCard }
                    }
                    if showsProductInfoCard, let info = Binding($productInfo) {
                        ProductInfoCard(draft: info, isExpanded: $productInfoExpanded, keys: attributeKeys,
                                        focus: $focusedField, field: Field.info)
                        if product.attributes == nil {
                            StatusLabel("No se pudieron cargar los atributos", tone: .caution)
                        }
                    }
                    EditBarcodesSection(productId: product.id, draft: $codes, failed: codesFailed,
                                        isAdding: $isAddingCode, typed: $newCodeText,
                                        onScan: { sheet = .scanCode },
                                        onMerge: { sheet = .merge(MergeTarget(id: $0.id, name: $0.name)) })
                    skuAndDescriptionCard
                    SectionHeader("Precio y costo")
                    priceCard
                    availabilityCard
                    actionsCard
                }
                .padding(.horizontal, DS.Space.gutterDetail)
                .padding(.top, 6)
            }
            .background(Color.ds.paper)
            .disabled(isSubmitting)
            .primaryActionBar(PrimaryActionBar(
                title: "Guardar cambios",
                doneTitle: "Guardado",
                summary: plan.problem,
                summaryTone: attempts > 0 ? .critical : .neutral,
                isSubmitting: isSubmitting,
                isDone: false,
                isReady: plan.canSave,
                ink: true,
                action: { Task { await save() } }
            ))
            .sensoryFeedback(.error, trigger: attempts)
            .formKeyboard(focus: $focusedField, order: focusOrder)
            .navigationTitle("Editar producto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        if plan.asksBeforeDiscarding { confirmsDiscard = true } else { dismiss() }
                    }
                    .disabled(isSubmitting)
                }
            }
            .alert(failure?.title ?? "", isPresented: $showsFailure) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure?.message ?? "")
            }
            .task { await loadCategories() }
            .task { await loadCodes() }
            .task { await loadMedicationLists() }
            .task(id: showsProductInfoCard ? draft.categoryId : nil) {
                if showsProductInfoCard { await loadAttributeKeys() }
            }
            // Anything that changes what Guardar sends asks the match again ("Usar el existente" writes the plan).
            .onChange(of: plan) { existing = nil }
        }
        // On the NavigationStack, not a card: one presentation host (see the stacked-modifiers note).
        .sheet(item: $sheet, onDismiss: {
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
            case .pause:
                PauseProductView(product: product) { updated in
                    product = updated
                    onChange(.updated(updated))
                }
            case .archive:
                ArchiveProductSheet(product: product) { archiveOutcome = $0 }
            case .scanCode:
                codeScanner
            case .merge(let target):
                MergeProductsSheet(kept: product, preset: target) { mergedId, units in
                    mergeOutcome = (mergedId, units)
                }
            case .newCategory:
                NewCategorySheet(parent: newCategoryParent) { addCategory($0) }
            }
        }
        .confirmationDialog("¿Descartar cambios?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
            Button("Descartar", role: .destructive) { dismiss() }
            Button("Seguir editando", role: .cancel) {}
        } message: {
            Text("Se perderá lo que cambiaste.")
        }
    }

    // MARK: - Nombre

    private var nameCard: some View {
        HStack(alignment: .top, spacing: DS.Space.s5) {
            VStack(alignment: .leading, spacing: 6) {
                CapLabel("Nombre")
                    .accessibilityHidden(true)
                TextField("Nombre", text: $draft.name,
                          prompt: Text("Como aparece en el ticket, con presentación"), axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                    .lineLimit(2...)
                    .textInputAutocapitalization(.words)
                    .formField(.name, focus: $focusedField)
                    .onChange(of: draft.name) { _, name in
                        // Return moves on instead of adding a line break; `rename` keeps a parts name's mode right.
                        guard name.contains("\n") else { return draft.rename(name) }
                        draft.rename(name.replacing("\n", with: ""))
                        focusedField = nil
                    }
                if let hint = ProductName.lengthHint(draft.name) {
                    Text(hint.text)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(hint.tone == .neutral ? Color.ds.muted : hint.tone.color)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("Generar nombre", systemImage: "wand.and.sparkles") {
                if let generatedName { draft.rename(generatedName) }
            }
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .buttonStyle(NameWandStyle())
            .disabled(generatedName == nil)
            .opacity(generatedName == nil ? 0.35 : 1)
            .accessibilityHint("Escribe en Nombre el nombre armado con la información; se guarda al tocar Guardar")
        }
        .padding(DS.Space.s5)
        .dsCardBackground()
    }

    // MARK: - Categoría | Subcategoría

    /// The boards' trailing "+" beside a select (owner only on the server; Editar is owner only).
    private func newCategoryButton(_ title: String, parent: ProductCategory?, enabled: Bool = true) -> some View {
        Button {
            focusedField = nil
            newCategoryParent = parent
            sheet = .newCategory
        } label: {
            Image(systemName: "plus")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ds.muted)
                .frame(width: 32, height: DS.minTapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.trailing, -6)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var categoryCard: some View {
        if let tree {
            let category = tree.categories.first { $0.id == categoryPick }
            let subcategories = tree.subcategories(of: categoryPick)
            let subcategory = subcategories.first { $0.id == subcategoryPick }
            rowLayout {
                BoardCell("Categoría") {
                    HStack(spacing: DS.Space.s1) {
                        BoardMenu(label: "Categoría", value: category?.name ?? "Sin categoría", isPlaceholder: category == nil) {
                            Picker("Categoría", selection: Binding(get: { categoryPick }, set: { pick($0, "") })) {
                                Text("Sin categoría").tag("")
                                ForEach(tree.categories) { Text($0.name).tag($0.id) }
                            }
                        }
                        newCategoryButton("Nueva categoría", parent: nil)
                    }
                }
                CardRule(vertical: !dynamicTypeSize.isAccessibilitySize)
                BoardCell("Subcategoría") {
                    HStack(spacing: DS.Space.s1) {
                        BoardMenu(label: "Subcategoría",
                                  value: subcategory?.name
                                    ?? (category == nil ? "Elige categoría" : subcategories.isEmpty ? "Sin subcategorías" : "Elegir"),
                                  isPlaceholder: subcategory == nil) {
                            Picker("Subcategoría", selection: Binding(get: { subcategoryPick }, set: { pick(categoryPick, $0) })) {
                                Text("Elegir").tag("")
                                ForEach(subcategories) { Text($0.name).tag($0.id) }
                            }
                        }
                        .disabled(subcategories.isEmpty)
                        newCategoryButton("Nueva subcategoría", parent: category, enabled: category != nil)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .dsCardBackground()
        } else if categoriesFailed {
            VStack(alignment: .leading, spacing: 0) {
                BoardCell("Categoría") {
                    Text(product.category?.name ?? "Sin categoría")
                        .foregroundStyle(Color.ds.ink)
                        .frame(minHeight: 30)
                }
                StatusLabel("No se pudieron cargar las categorías", tone: .caution)
                    .padding([.horizontal, .bottom], DS.Space.s5)
            }
            .dsCardBackground()
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                .dsCardBackground()
        }
    }

    /// A user pick: the product's category is the subcategory when there is one. The info card's fields follow it,
    /// keeping a filled field the new card lacks as a custom row.
    private func pick(_ category: String, _ subcategory: String) {
        categoryPick = category
        subcategoryPick = subcategory
        draft.categoryId = CategoryTree.categoryId(category: category, subcategory: subcategory) ?? ""
        let names = templateNames
        productInfo?.moveTemplate(category: names.category, subcategory: names.subcategory)
    }

    private func addCategory(_ created: ProductCategory) {
        tree = tree?.adding(created)
        let picks = CategoryTree.picks(afterCreating: created)
        pick(picks.category, picks.subcategory)
    }

    /// The board's ATTRS table goes by the category's and subcategory's names.
    private var templateNames: (category: String?, subcategory: String?) {
        guard let tree else { return (product.category?.name, nil) }
        return (tree.categories.first { $0.id == categoryPick }?.name,
                tree.subcategories(of: categoryPick).first { $0.id == subcategoryPick }?.name)
    }

    // MARK: - Información del medicamento

    private func medicationFooter(_ plan: EditProductSave) -> String? {
        if plan.presentationWaits {
            return "La presentación se guarda cuando el medicamento tenga principio activo con dosis, forma y vía."
        }
        if !isLinked && medication.gapLabel != nil && !medication.isEmpty {
            return "Sin principio activo con dosis, forma y vía no se vincula a un medicamento; lo demás sí se guarda."
        }
        return isLinked ? "Cambiar el principio activo, la forma o la vía cambia solo este producto." : nil
    }

    private func existingBanner(_ found: MedicationDefinitionSummary) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            Text(MedicationEditPlan.existingLine(found))
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.ds.ink)
            Button {
                Task { await useExisting(found) }
            } label: {
                Text("Usar el existente")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 14)
                    .frame(minHeight: DS.minTapSize)
                    .foregroundStyle(Color.ds.card)
                    .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.ctl))
            }
            .buttonStyle(.plain)
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCardBackground()
    }

    /// A linked medication's receta and controlado (PATCH with the product's fields).
    @ViewBuilder
    private var prescriptionCard: some View {
        if let fields = Binding($draft.medication) {
            VStack(spacing: 0) {
                switchRow("Requiere receta", isOn: fields.requiresPrescription)
                CardRule()
                switchRow("Controlado", isOn: fields.isControlled)
            }
            .dsCardBackground()
        }
    }

    private func switchRow(_ title: String, note: String? = nil, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                if let note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Color.ds.faint)
                }
            }
        }
        .tint(Color.ds.sel)
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, 6)
        .frame(minHeight: 48)
    }

    // MARK: - SKU + Descripción

    private var skuAndDescriptionCard: some View {
        VStack(spacing: 0) {
            BoardCell("SKU") {
                TextField("SKU", text: $draft.sku, prompt: Text("Sin SKU"))
                    .monospaced()
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .frame(minHeight: 30)
                    .formField(.sku, focus: $focusedField)
            }
            CardRule()
            BoardCell("Descripción · opcional") {
                TextField("Descripción", text: $draft.description,
                          prompt: Text("Uso, indicaciones o notas para el mostrador"), axis: .vertical)
                    .font(.footnote)
                    .lineLimit(3...6)
                    .formField(.description, focus: $focusedField)
            }
        }
        .dsCardBackground()
    }

    // MARK: - Precio y costo

    /// Costo is read-only (it is corrected from its receiving); Precio follows Editar precio's rules.
    private var priceCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            rowLayout {
                BoardCell("Costo · MXN") {
                    Text(product.formattedCost ?? "Sin costo")
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(product.averageCost == nil ? Color.ds.faint : Color.ds.ink)
                        .frame(minHeight: 30)
                }
                CardRule(vertical: !dynamicTypeSize.isAccessibilitySize)
                BoardCell("Precio") {
                    if canEditPrice {
                        BoardMoneyField(title: "Precio", value: $price, focus: $focusedField, field: Field.price)
                    } else {
                        Text(product.formattedPrice ?? "Sin precio")
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .frame(minHeight: 30)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            CardRule()
            marginLine
            if plan.price != nil {
                if canChooseStores {
                    CardRule()
                    switchRow("Aplicar en todas las sucursales", isOn: $everyStore)
                }
                if product.hasSquareSync == true {
                    CardRule()
                    switchRow("Actualizar en Square", isOn: $syncToSquare)
                }
                CardRule()
                Text(PriceEditing.scopeNote(allLocations: canChooseStores && everyStore, syncToSquare: syncToSquare,
                                            inSquare: product.hasSquareSync == true,
                                            storeName: authManager.currentLocation?.name ?? "esta sucursal",
                                            isOwner: authManager.isOwner))
                    .font(.caption)
                    .foregroundStyle(Color.ds.faint)
                    .padding(.horizontal, DS.Space.s5)
                    .padding(.vertical, 10)
            }
            CardRule()
            Text("Costo se corrige desde su recepción")
                .font(.caption)
                .foregroundStyle(Color.ds.faint)
                .padding(.horizontal, DS.Space.s5)
                .padding(.vertical, 10)
        }
        .dsCardBackground()
    }

    /// "40% · $8.00 por unidad" at the typed price and the current cost.
    private var marginLine: some View {
        let margin = product.averageCost.flatMap { cost in
            cost >= 0 ? price.flatMap { PriceMargin(price: $0, cost: cost) } : nil
        }
        return HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3 + 1) {
            CapLabel("Margen")
            Text(margin?.line ?? "Sin costo o sin precio")
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(margin.map { $0.boardTone == .neutral ? Color.ds.ink : $0.boardTone.color } ?? Color.ds.faint)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, 10)
    }

    // MARK: - Sucursales y Square (read-only: PATCH /products/:id takes neither)

    private var availabilityCard: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { availabilityExpanded.toggle() }
            } label: {
                HStack(spacing: DS.Space.s3) {
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        Text("Sucursales y Square")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.ds.ink)
                        Text("\(soldAt) · \(product.hasSquareSync == true ? "Con Square" : "Sin Square")")
                            .font(.caption)
                            .foregroundStyle(Color.ds.faint)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.ds.faint)
                        .rotationEffect(.degrees(availabilityExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, DS.Space.s5)
                .frame(minHeight: 52)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(availabilityExpanded ? "Abierto" : "Cerrado")
            if availabilityExpanded {
                CardRule()
                DSRow(title: "Se vende en", subtitle: soldAt)
                CardRule()
                DSRow(title: "Square", subtitle: squareStatus)
            }
        }
        .dsCardBackground()
    }

    private var squareStatus: String {
        guard product.hasSquareSync == true else { return "No está en Square" }
        guard let synced = product.squareDataSyncedAt else { return "Sincronizado" }
        return "Sincronizado · \(synced.formatted(.relative(presentation: .named)))"
    }

    // MARK: - Pausar · Fusionar · Archivar

    private var actionsCard: some View {
        VStack(spacing: 0) {
            if canPause {
                Button { sheet = .pause } label: {
                    DSRow(title: "Pausar venta",
                          subtitle: "Deja de alertar en \(authManager.currentLocation?.name ?? "esta sucursal") hasta que recibas inventario")
                }
                .buttonStyle(.plain)
                CardRule()
            }
            Button { sheet = .merge(nil) } label: {
                DSRow(title: "Fusionar productos",
                      subtitle: "Une un producto duplicado con este: el otro se archiva y todo lo suyo pasa aquí.")
            }
            .buttonStyle(.plain)
            CardRule()
            Button(role: .destructive) { sheet = .archive } label: {
                Text("Archivar producto")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.out)
                    .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .dsCardBackground()
        .padding(.top, DS.Space.s6)
        .padding(.bottom, DS.Space.s6)
    }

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

    // MARK: - Loading

    private func loadCodes() async {
        do {
            let response: ProductBarcodesResponse = try await APIClient.shared.request(endpoint: .productBarcodes(id: product.id))
            codes = BarcodeEditDraft(response.data)
        } catch {
            if !NetworkError.isCancellation(error) { codesFailed = true }
        }
    }

    /// The chips; quiet on failure (the board's own chips show instead). `categoryId` only when there is one.
    private func loadAttributeKeys() async {
        do {
            let response: AttributeKeysResponse = try await APIClient.shared.request(
                endpoint: .productAttributeKeys, queryParams: draft.categoryId.isEmpty ? nil : ["categoryId": draft.categoryId])
            attributeKeys = response.data.keys.map(\.key)
        } catch {
            if !NetworkError.isCancellation(error) { attributeKeys = [] }
        }
    }

    /// Then the info card, from the category's names (or the product's own category name when they failed).
    private func loadCategories() async {
        do {
            let response: ProductCategoriesResponse = try await APIClient.shared.request(endpoint: .productCategories)
            let tree = CategoryTree(response.categories)
            let selection = tree.selection(for: draft.categoryId)
            self.tree = tree
            categoryPick = selection.category ?? ""
            subcategoryPick = selection.subcategory ?? ""
        } catch {
            if NetworkError.isCancellation(error) { return }
            categoriesFailed = true
        }
        let names = templateNames
        productInfo = NewProductInfoDraft(loading: product.editInfo, attributes: product.attributes ?? [],
                                          category: names.category, subcategory: names.subcategory)
    }

    /// Forms, routes and the ingredient list for the medicine card; a failed call keeps the documented lists.
    private func loadMedicationLists() async {
        async let options: MedicationOptionsResponse? = try? APIClient.shared.request(endpoint: .medicationOptions)
        let ingredients: ActiveIngredientsResponse? = try? await APIClient.shared.request(endpoint: .activeIngredients)
        knownIngredients = ingredients?.activeIngredients ?? []
        if let options = await options, !options.data.forms.isEmpty, !options.data.routes.isEmpty {
            forms = options.data.forms
            routes = options.data.routes
        }
    }

    /// Owner only (the endpoint's role), never for a linked product (ALREADY_A_MEDICATION), only while the card has
    /// no principio, forma or vía. Never runs by itself.
    private var canDetect: Bool { authManager.isOwner && !isLinked && medication.canDetect }

    /// Fills the card's empty fields from the name; nothing is saved until Guardar.
    private func detect() async {
        isDetecting = true
        detectNote = nil
        defer { isDetecting = false }
        do {
            let response: MedicationSuggestionResponse = try await APIClient.shared.request(
                endpoint: .medicationSuggestion(id: product.id))
            guard let suggestion = response.data.suggestion,
                  medication.apply(suggestion, known: knownIngredients, forms: forms, routes: routes) else {
                detectNote = "No se pudo detectar"
                return
            }
        } catch {
            detectNote = MedicationLink.message(for: error)
        }
    }

    // MARK: - Guardar

    /// A new definition is checked first (nothing is written yet): another one that matches asks "Usar el
    /// existente"; the product's own needs no relink.
    private func save() async {
        guard !isSubmitting else { return }
        let plan = plan
        guard plan.canSave else {
            attempts += 1
            return
        }
        focusedField = nil
        var link: MedicationLinkRequest?
        if case .save(let definition, _) = plan.medication {
            isSubmitting = true
            do {
                let response: MedicationMatchResponse = try await APIClient.shared.request(
                    endpoint: .matchMedicationDefinition, body: definition)
                isSubmitting = false
                if let found = response.data.definition, found.id != product.medicationDefinitionId {
                    existing = found
                    return
                }
                link = MedicationEditPlan.request(definition, match: response.data.definition,
                                                  currentId: product.medicationDefinitionId)
            } catch {
                isSubmitting = false
                fail(MedicationLink.message(for: error), error)
                return
            }
        }
        await write(plan, link: link)
    }

    /// The same checks as Guardar: the plan may have changed since the match (the banner clears when it does).
    private func useExisting(_ found: MedicationDefinitionSummary) async {
        guard !isSubmitting else { return }
        let plan = plan
        guard plan.canSave, case .save(let definition, _) = plan.medication else {
            attempts += 1
            return
        }
        focusedField = nil
        await write(plan, link: MedicationEditPlan.request(definition, match: found, currentId: product.medicationDefinitionId))
    }

    /// The steps in `EditProductSave`'s order. A failed step stops the rest and says what saved; what saved becomes
    /// the baseline, so Guardar again sends only what's left.
    private func write(_ plan: EditProductSave, link: MedicationLinkRequest?) async {
        isSubmitting = true
        defer { isSubmitting = false }
        existing = nil
        let api = APIClient.shared
        let info = showsProductInfoCard ? productInfo : nil
        let card = medication
        var saved: [EditProductSave.Step] = []
        var step = EditProductSave.Step.fields
        /// What saved is the new baseline (the medication card's part of it by step).
        func done(_ step: EditProductSave.Step) {
            medicationOriginal = EditProductSave.baseline(medicationOriginal, edited: card, saved: step)
            saved.append(step)
        }
        do {
            if let patch = plan.patch {
                try await api.requestVoid(endpoint: .updateProduct(id: product.id), body: patch)
                draft.markSaved(info)
                done(.fields)
            }
            step = .price
            if let newPrice = plan.price {
                let locationId = authManager.currentLocation?.id
                let response: APIResponse<UpdatePriceResponse> = try await api.request(
                    endpoint: .updateProductPrice(id: product.id),
                    body: UpdatePriceRequest(sellingPrice: newPrice, locationId: locationId,
                                             syncToSquare: syncToSquare, applyToAllLocations: canChooseStores && everyStore))
                let updated = try response.requireData().product
                ProductCacheManager.shared.saveProduct(updated, from: locationId)
                currentPrice = updated.sellingPrice
                done(.price)
            }
            step = .codes
            if plan.steps.contains(.codes), let codes {
                let response: ProductBarcodesResponse = try await api.request(
                    endpoint: .setProductBarcodes(id: product.id), body: codes.body)
                self.codes = BarcodeEditDraft(response.data)
                ProductCacheManager.shared.setExtraCodes(response.data.rowCodes, main: response.data.main?.code, productId: product.id)
                done(.codes)
            }
            step = .medication
            if case .save(_, let method) = plan.medication, let link {
                let response: MedicationLinkResponse = try await api.request(
                    endpoint: method == .put ? .relinkMedication(id: product.id) : .linkMedication(id: product.id), body: link)
                product.medicationDefinitionId = response.data.definitionId ?? link.definitionId ?? product.medicationDefinitionId
                done(.medication)
            }
            step = .attributes
            if let attributes = plan.attributes {
                let response: ProductAttributesResponse = try await api.request(
                    endpoint: .setProductAttributes(id: product.id), body: attributes)
                product.attributes = response.data.attributes
                done(.attributes)
            }
            step = .presentation
            if let patch = plan.presentationPatch {
                try await api.requestVoid(endpoint: .updateProduct(id: product.id), body: patch)
                done(.presentation)
            }
            step = .aliases
            if let aliases = plan.aliases {
                try await api.requestVoid(endpoint: .setSearchAliases(id: product.id), body: ["searchAliases": aliases])
                done(.aliases)
            }
        } catch {
            if !saved.isEmpty { onChange(.saved) }
            guard !NetworkError.isCancellation(error) else { return }
            if step == .medication, MedicationLink.needsRefetch(error) { await refetch() }
            let reason = step == .medication ? MedicationLink.message(for: error) : ProductEditDraft.message(for: error)
            failure = ("No se pudo guardar", EditProductSave.failureMessage(
                saved: saved, pending: plan.steps.filter { !saved.contains($0) }, reason: reason))
            showsFailure = true
            return
        }
        onChange(.saved)
        dismiss()
    }

    /// The relink was refused because the product changed: the card's baseline and link come from the server again
    /// (what was typed stays); never retried by itself.
    private func refetch() async {
        guard let response: ProductDetailResponse = try? await APIClient.shared.request(
            endpoint: .getProduct(id: product.id),
            queryParams: authManager.currentLocation.map { ["locationId": $0.id] }) else { return }
        product = response.data
        medicationOriginal = Self.medicationCard(response.data)
    }

    private func fail(_ message: String, _ error: Error) {
        guard !NetworkError.isCancellation(error) else { return }
        failure = ("No se pudo guardar", message)
        showsFailure = true
    }
}

/// The board's 44 x 60 filled square beside Nombre.
private struct NameWandStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.ds.ink)
            .frame(width: DS.minTapSize, height: 60)
            .background(Color.ds.line2.opacity(configuration.isPressed ? 0.6 : 1), in: .rect(cornerRadius: DS.Radius.ctl))
            .contentShape(.rect)
    }
}

/// POST / PUT /products/:id/medication → `{ data: { product, definitionId } }` (the product is re-fetched by the detail).
private struct MedicationLinkResponse: Decodable {
    struct Payload: Decodable { let definitionId: String? }
    let data: Payload
}

private enum EditProductSheet: Identifiable {
    case pause, archive, scanCode
    /// Fusionar productos: the duplicate when it comes from a taken code, else nil (pick one).
    case merge(MergeTarget?)
    /// "+ Nueva categoría" / "+ Nueva subcategoría" (the parent is in `newCategoryParent`).
    case newCategory

    var id: String {
        switch self {
        case .pause: "pause"
        case .archive: "archive"
        case .scanCode: "scan-code"
        case .merge: "merge"
        case .newCategory: "new-category"
        }
    }
}
