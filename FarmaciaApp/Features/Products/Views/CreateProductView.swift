import SwiftUI
import CoreImage
import FarmaciaKit

// MARK: - Create Product View
//
// Board: docs/design/boards/NewProduct.dc.html, card for card on the paper canvas: Escaneado banner (or the
// Código de barras field) → Nombre + FOTO → Costo · MXN | Precio + Margen → Inventario inicial →
// "Más detalles · opcional": Categoría | Subcategoría, Información del medicamento / del producto, SKU +
// Descripción → Sucursales y Square (folded: Vender en todas las sucursales / Sincronizar con Square). Bottom bar: "Falta: …" and Guardar producto (looks disabled until ready, but a
// tap still shows what's missing on the fields).
// Presentation rules:
//   - The photo flow (camera/library → crop → preview) is FarmaciaKit
//     `PhotoFlow` on one full-screen cover (`.productPhotoFlow`), shared with
//     the product detail.
//   - The photo source is a `Menu` (no dialog to animate away before the camera
//     or library can open).
//   - The supplier is chosen by a push, not a sheet. The barcode scanner sheet
//     hangs off its own card, away from the photo flow's presentations.

struct CreateProductView: View {
    @EnvironmentObject var authManager: AuthManager
    @Environment(\.dismiss) var dismiss
    @StateObject private var viewModel: CreateProductViewModel

    // Photo state
    @State private var selectedImage: UIImage?
    @State private var originalCroppedImage: UIImage?
    @State private var liftedImage: UIImage?
    @State private var backgroundRemoved = true
    @State private var isLiftingSubject = false
    @State private var photoFlow = PhotoFlow<UIImage>()
    /// The name read from the photo when Nombre was already typed: offered, never forced.
    @State private var nameSuggestion: String?
    @State private var isReadingPhoto = false
    @State private var photoReadTask: Task<Void, Never>?
    /// What a photo put in Nombre / Descripción, so a new photo can replace its
    /// own guess but never what was typed.
    @State private var autoFilledName: String?
    @State private var autoFilledDescription: String?
    @State private var showDiscardConfirmation = false
    @State private var showScanner = false
    @State private var showLotScanner = false
    /// Editar on the Escaneado banner: the scanned code becomes a field.
    @State private var editsBarcode = false

    /// The margin chip picked; the price follows the cost while it's on.
    @State private var marginPick = MarginPick()
    /// Información del medicamento: opens when a medication category is picked, closes for another.
    @State private var medicationExpanded = false
    /// Both switches start on, so the card starts folded and says what they are set to.
    @State private var availabilityExpanded = false
    /// Información del producto: open by default (the board).
    @State private var productInfoExpanded = true
    /// "+ Nueva categoría" (no parent) or "+ Nueva subcategoría" (the picked category).
    @State private var addsCategory = false
    @State private var newCategoryParent: ProductCategory?
    /// Failed taps on Guardar: errors show from the first one; each one shakes.
    @State private var attempts = 0

    /// The board's 90 pt quantity and "uds" columns, scaled with Dynamic Type.
    @ScaledMetric private var quantityWidth: CGFloat = 90

    /// Anything entered (photo included): the sheet can't be swiped away and
    /// Cancelar asks before discarding it.
    private var hasUnsavedChanges: Bool {
        viewModel.hasChanges(hasPhoto: selectedImage != nil)
    }

    private enum Field: Hashable {
        case name, unitCost, sellingPrice, sku, gtin, quantity, batchNumber, description
        case medication(MedicationInfoDraft.Field)
        case info(NewProductInfoDraft.Field)
    }
    @FocusState private var focusedField: Field?

    /// Top to bottom, as the board: barcode (when it's a field), name, cost, price, stock, SKU, description.
    private var focusOrder: FocusOrder<Field> {
        FocusOrder((showsBarcodeField ? [.gtin] : []) + [.name, .unitCost, .sellingPrice]
            + (showsInitialStock ? [.quantity] + (createsStock ? [.batchNumber] : []) : [])
            + (showsMedicationCard && medicationExpanded ? viewModel.medicationInfo.fieldOrder.map(Field.medication) : [])
            + (showsProductInfoCard && productInfoExpanded ? viewModel.productInfo.fieldOrder.map(Field.info) : [])
            + [.sku, .description])
    }

    /// Only once a medication category is chosen (Fredy: nothing to show until then). Not when the categories
    /// failed to load either: the card is only sent under a medication category.
    private var showsMedicationCard: Bool {
        viewModel.tree != nil && viewModel.isMedicationCategory
    }

    /// Any other category, once one is chosen (none until then, Fredy). Owner only: its PATCH and attributes are
    /// owner calls (the marca alone would ride in the create, but a card of one field isn't the board).
    private var showsProductInfoCard: Bool {
        viewModel.tree != nil && viewModel.categoryId != nil && !viewModel.isMedicationCategory && authManager.isOwner
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func field(for issue: ProductDraft.Issue) -> Field {
        switch issue {
        case .nameMissing: .name
        case .costNeeded: .unitCost
        case .priceMissing, .priceNotPositive: .sellingPrice
        case .barcodeInvalid: .gtin
        }
    }

    /// The message under `field`, once the user has tried to create.
    private func error(_ field: Field) -> String? {
        guard attempts > 0 else { return nil }
        return viewModel.issues.first { self.field(for: $0) == field }?.message
    }

    /// What keeps Información del producto from saving (shown on the card).
    private var infoError: String? { showsProductInfoCard ? viewModel.productInfo.error : nil }

    private var createsStock: Bool { (viewModel.initialStock ?? 0) > 0 }

    /// Opened from a scan with the code untouched: the Escaneado banner instead of the field.
    private var showsBarcodeField: Bool { scannedCode == nil || editsBarcode }

    // Optional prefilled barcode (from the scanner) — seeded directly into the
    // StateObject at construction time rather than via .onAppear, since
    // .onAppear on a Form inside a freshly-presented sheet doesn't reliably
    // fire in time on the very first presentation.
    private let scannedCode: String?
    /// The created product, so the list it was opened from shows it right
    /// away (ProductsViewModel.insertProduct).
    private let onCreated: ((Product) -> Void)?
    /// Set by the scanner: closing goes back to it (with the product the server
    /// created, nil when cancelled or queued offline, and the cost typed for Recibir's
    /// form) instead of dismissing its whole sheet.
    private let onClose: ((Product?, Double?) -> Void)?
    /// False from the scanner's Recibir: its receive form takes the stock, so entering it here
    /// too would add it twice. Contar shows it (cost and supplier stick); the count form then
    /// starts at that stock, and saving it marks the product counted.
    private let showsInitialStock: Bool

    init(prefillBarcode: String? = nil, showsInitialStock: Bool = true,
         onCreated: ((Product) -> Void)? = nil, onClose: ((Product?, Double?) -> Void)? = nil) {
        self.scannedCode = prefillBarcode?.isEmpty == false ? prefillBarcode : nil
        self.showsInitialStock = showsInitialStock
        self.onCreated = onCreated
        self.onClose = onClose
        _viewModel = StateObject(wrappedValue: CreateProductViewModel(prefillBarcode: prefillBarcode))
    }

    private func close() {
        if let onClose { onClose(viewModel.createdProduct, viewModel.costPrice) } else { dismiss() }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Space.rowGap) {
                    if showsBarcodeField { barcodeCard } else { scannedBanner }
                    nameCard
                    SectionHeader("Precio y costo")
                        .padding(.top, -DS.Space.s1)
                    priceCard
                    if showsInitialStock { stockCard }

                    SectionHeader("Clasificación · opcional")
                    categoryCard
                    if showsMedicationCard || showsProductInfoCard {
                        SectionHeader("Información")
                    }
                    if showsMedicationCard {
                        MedicationInfoCard(
                            draft: $viewModel.medicationInfo,
                            isExpanded: $medicationExpanded,
                            forms: viewModel.forms,
                            routes: viewModel.routes,
                            footer: nil,
                            focus: $focusedField,
                            field: Field.medication,
                            detection: viewModel.nameSuggestion.map { _ in .offer { viewModel.useNameSuggestion() } }
                        )
                    }
                    if showsProductInfoCard {
                        ProductInfoCard(
                            draft: $viewModel.productInfo,
                            isExpanded: $productInfoExpanded,
                            keys: viewModel.attributeKeys,
                            focus: $focusedField,
                            field: Field.info
                        )
                    }
                    skuAndDescriptionCard
                    availabilityCard
                }
                .padding(.horizontal, DS.Space.gutterDetail)
                .padding(.top, 6)
            }
            .background(Color.ds.paper)
            .disabled(viewModel.isSubmitting || viewModel.isDone)
            .primaryActionBar(PrimaryActionBar(
                title: "Guardar producto",
                doneTitle: "Producto creado",
                summary: viewModel.missingLine ?? infoError,
                summaryTone: attempts > 0 ? .critical : .neutral,
                isSubmitting: viewModel.isSubmitting,
                isDone: viewModel.isDone,
                isReady: viewModel.issues.isEmpty && infoError == nil,
                ink: true,
                action: submit
            ))
            .sensoryFeedback(.error, trigger: attempts)
            .formKeyboard(focus: $focusedField, order: focusOrder)
            // Swiping the sheet down would lose what's been entered.
            .interactiveDismissDisabled(hasUnsavedChanges || viewModel.isSubmitting)
            .productPhotoFlow($photoFlow, onCropped: photoCropped) {
                if let originalCroppedImage {
                    ProductPhotoPreviewView(
                        liftedImage: liftedImage,
                        originalImage: originalCroppedImage,
                        backgroundRemoved: $backgroundRemoved,
                        isLifting: isLiftingSubject,
                        onRetake: { photoFlow.retake() },
                        onDone: { photoFlow.cancel() }
                    )
                }
            }
            .onChange(of: backgroundRemoved) { _, removed in
                guard let originalCroppedImage else { return }
                selectedImage = removed ? (liftedImage ?? originalCroppedImage) : originalCroppedImage
            }
            .task {
                await viewModel.loadSuppliers()
            }
            .task { await viewModel.loadCategories() }
            .task { await viewModel.loadMedicationLists() }
            // A new category starts without a subcategory.
            .onChange(of: viewModel.categoryPick) { viewModel.subcategoryPick = "" }
            .onChange(of: viewModel.isMedicationCategory) { _, isMedication in medicationExpanded = isMedication }
            .onChange(of: viewModel.categoryId, initial: true) { viewModel.useInfoTemplate() }
            .onChange(of: viewModel.tree) { viewModel.useInfoTemplate() }
            .task(id: showsProductInfoCard ? viewModel.categoryId : nil) {
                if showsProductInfoCard { await viewModel.loadAttributeKeys() }
            }
            // Load Apple Intelligence now, so the first photo isn't lost to a cold start.
            .task { ModelProductNamer.prewarm() }
            // Closing the sheet stops a photo reading still in flight.
            .onDisappear { photoReadTask?.cancel() }
            .onChange(of: viewModel.createdProduct) { _, product in
                if let product { onCreated?(product) }
            }
            // Detectado del nombre: re-asked ~600 ms after the name, category or card stops changing.
            .task(id: [viewModel.name, viewModel.categoryId ?? "", String(viewModel.medicationInfo.isEmpty)]) {
                await viewModel.suggestFromName(allowed: authManager.isOwner || authManager.isManager)
            }
            .task(id: viewModel.isDone) {
                guard viewModel.isDone else { return }
                // Long enough to read the checkmark, short enough not to wait on.
                try? await Task.sleep(for: .milliseconds(600))
                close()
            }
            .navigationTitle("Nuevo producto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        if hasUnsavedChanges {
                            showDiscardConfirmation = true
                        } else {
                            close()
                        }
                    }
                    .disabled(viewModel.isSubmitting || viewModel.isDone)
                }
            }
            .alert("Error", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage)
            }
            .alert(
                viewModel.successMessage.hasPrefix("Sin conexión") ? "Sin conexión" : "Producto creado",
                isPresented: $viewModel.showSuccess
            ) {
                Button("OK") {
                    close()
                }
            } message: {
                Text(viewModel.successMessage)
            }
        }
        // On the NavigationStack, not the category card (stacked presentations: see the project note).
        .sheet(isPresented: $addsCategory) {
            NewCategorySheet(parent: newCategoryParent) { viewModel.addCategory($0) }
        }
        // On the NavigationStack: the scroll view already hosts the photo flow's cover, and
        // a cover presented from a Form cell closes right away (see ReceiveInventoryFormView).
        .fullScreenCover(isPresented: $showLotScanner) {
            LotScannerView { scan in
                if let lot = scan.lot { viewModel.batchNumber = lot }
                if let expiry = scan.expiry { viewModel.expiryMonth = expiry }
            }
        }
        // On the NavigationStack, not the Cancelar button: attached to the button,
        // iOS 26 shrinks the dialog back into it before the sheet may start
        // closing — a half-second stall after Descartar (measured on device).
        // Not on the scroll view either: it already hosts other presentations.
        .confirmationDialog(
            "¿Descartar producto?",
            isPresented: $showDiscardConfirmation,
            titleVisibility: .visible
        ) {
            Button("Descartar", role: .destructive) { close() }
            Button("Seguir editando", role: .cancel) {}
        } message: {
            Text("Se perderá la información que ingresaste.")
        }
    }

    // MARK: - Código de barras

    /// Side by side; stacked at accessibility text sizes.
    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
    }

    private var scannedBanner: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        return AnyLayout(stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s1))
                                 : AnyLayout(HStackLayout(spacing: DS.Space.s4 - 1))) {
            Image(systemName: "barcode.viewfinder")
                .font(.footnote)
                .foregroundStyle(Color.ds.muted)
                .accessibilityHidden(true)
            CapLabel("Escaneado")
            Text(viewModel.gtin)
                .font(.footnote.monospaced().weight(.medium))
                .foregroundStyle(Color.ds.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Editar") {
                editsBarcode = true
                // The field exists on the next update; focus it then.
                Task { focusedField = .gtin }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.ds.ink)
            .padding(.horizontal, 10)
            .frame(minHeight: DS.minTapSize)
            .contentShape(.rect)
            .buttonStyle(.plain)
            .accessibilityLabel("Editar código de barras")
        }
        .padding(.leading, DS.Space.s5)
        .padding(.trailing, 2)
        .padding(.vertical, stacked ? DS.Space.s3 : 0)
        .frame(minHeight: DS.minTapSize)
        .dsCardBackground()
        .accessibilityElement(children: .contain)
    }

    private var barcodeCard: some View {
        BoardCell("Código de barras") {
            HStack(spacing: DS.Space.s3 + 1) {
                TextField("Código de barras", text: $viewModel.gtin, prompt: Text("Escanear o escribir"))
                    .keyboardType(.numberPad)
                    .monospaced()
                    .frame(minHeight: 30)
                    .formField(.gtin, focus: $focusedField)
                Button {
                    focusedField = nil
                    showScanner = true
                } label: {
                    Label("Escanear", systemImage: "barcode.viewfinder")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: DS.minTapSize)
                        .foregroundStyle(Color.ds.card)
                        .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.ctl))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Escanear código de barras")
            }
            .fieldError(error(.gtin), shake: attempts, field: Field.gtin)
        }
        .padding(.bottom, 4)
        .dsCardBackground()
        // On this card, not the scroll view: the scroll view hosts the photo flow's cover.
        .sheet(isPresented: $showScanner) { barcodeScanner }
    }

    // MARK: - Nombre + foto

    private var nameCard: some View {
        HStack(alignment: .top, spacing: DS.Space.s5) {
            VStack(alignment: .leading, spacing: 6) {
                CapLabel("Nombre")
                    .accessibilityHidden(true)
                // Wraps and grows, so a long medicine name stays readable.
                // Return moves on instead of adding a line break.
                TextField("Nombre", text: $viewModel.name,
                          prompt: Text("Como aparece en el ticket, con presentación").foregroundStyle(Color.ds.muted), axis: .vertical)
                    // The empty prompt is body-sized; typing switches to the big title.
                    .font(viewModel.name.isEmpty ? .body : .title3.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                    .lineLimit(2...)
                    .textInputAutocapitalization(.words)
                    .formField(.name, focus: $focusedField)
                    .onChange(of: viewModel.name) { _, name in
                        guard name.contains("\n") else { return }
                        viewModel.name = name.replacing("\n", with: "")
                        focusedField = .unitCost
                    }

                if isReadingPhoto {
                    Label("Leyendo foto…", systemImage: "text.viewfinder")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                } else if let nameSuggestion {
                    Button("Sugerencia: \(nameSuggestion) · Usar", systemImage: "sparkles") {
                        viewModel.name = nameSuggestion
                        // Still the photo's guess: the next photo may replace it.
                        autoFilledName = nameSuggestion
                        self.nameSuggestion = nil
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                }

                if let hint = ProductName.lengthHint(viewModel.name) {
                    Text(hint.text)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(hint.tone == .neutral ? Color.ds.muted : hint.tone.color)
                }
            }
            .fieldError(error(.name), shake: attempts, field: Field.name)
            .frame(maxWidth: .infinity, alignment: .leading)

            photoButton
        }
        .padding(DS.Space.s5)
        .dsCardBackground()
    }

    // MARK: - Costo | Precio + Margen

    private var priceCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                moneyCell("Costo · MXN", spoken: "Costo", value: $viewModel.costPrice, field: .unitCost)
                CardRule(vertical: true)
                moneyCell("Precio", spoken: "Precio", value: $viewModel.sellingPrice, field: .sellingPrice)
            }
            .fixedSize(horizontal: false, vertical: true)
            CardRule()
            marginLine
            if let cost = viewModel.costPrice, cost > 0 {
                CardRule()
                MarginChips(
                    options: PriceSuggestion.chips.map { margin in
                        .init(label: "\(Int(margin))%", margin: margin,
                              price: PriceSuggestion.price(cost: cost, marginPercent: margin))
                    },
                    selected: marginPick.selected,
                    onSelect: { margin in
                        marginPick.selected = margin
                        viewModel.sellingPrice = marginPick.price(forCost: cost)
                    },
                    onOther: {
                        marginPick.selected = nil
                        focusedField = .sellingPrice
                    },
                    result: nil,
                    onRelease: { marginPick.selected = nil },
                    showsHeader: false
                )
                .padding(.horizontal, DS.Space.s5)
                .padding(.vertical, DS.Space.s2)
                .transition(.opacity)
            }
        }
        .dsCardBackground()
        .animation(.default, value: viewModel.costPrice != nil)
        .onChange(of: viewModel.costPrice) { _, cost in
            if let price = marginPick.price(forCost: cost) {
                viewModel.sellingPrice = price
            }
        }
        .onChange(of: viewModel.sellingPrice) { _, price in
            marginPick.priceTyped(price, cost: viewModel.costPrice)
        }
    }

    private func moneyCell(_ title: String, spoken: String, value: Binding<Double?>, field: Field) -> some View {
        BoardCell(title) {
            BoardMoneyField(title: spoken, value: value, focus: $focusedField, field: field)
                .fieldError(error(field), shake: attempts, field: field)
        }
    }

    /// "40% · $8.00 por unidad" in ink, the low/out color only when the margin is thin or a loss.
    private var marginLine: some View {
        let margin = viewModel.costPrice.flatMap { cost in
            cost >= 0 ? viewModel.sellingPrice.flatMap { PriceMargin(price: $0, cost: cost) } : nil
        }
        return HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3 + 1) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3 + 1) {
                CapLabel("Margen")
                Text(margin?.line ?? "Captura costo y precio")
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(margin.map { $0.boardTone == .neutral ? Color.ds.ink : $0.boardTone.color } ?? Color.ds.faint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // The release button stays its own VoiceOver element.
            .accessibilityElement(children: .combine)
            if marginPick.selected != nil {
                Button("Quitar margen", systemImage: "xmark.circle.fill") { marginPick.selected = nil }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Color.ds.faint)
                    .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize)
                    .buttonStyle(.borderless)
                    .accessibilityHint("El precio se queda como precio fijo")
            }
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, marginPick.selected == nil ? 10 : 0)
    }

    // MARK: - Inventario inicial

    private var stockCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                CapLabel("Inventario inicial")
                    .accessibilityHidden(true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s3 + 1) {
                        minusButton
                        quantityField(udsWidth: quantityWidth)
                            .frame(maxWidth: .infinity)
                        plusButton
                    }
                    // Accessibility sizes: the number on its own line, − and + under it.
                    VStack(spacing: 6) {
                        quantityField(udsWidth: nil)
                        HStack {
                            minusButton
                            Spacer()
                            plusButton
                        }
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s2) { quickAdds([1, 2, 5, 10]) }
                    VStack(spacing: 0) {
                        HStack(spacing: DS.Space.s2) { quickAdds([1, 2]) }
                        HStack(spacing: DS.Space.s2) { quickAdds([5, 10]) }
                    }
                }
            }
            .padding(.top, 10)
            .padding(.horizontal, DS.Space.s5)
            .padding(.bottom, 4)

            if createsStock {
                stockDetails
            } else {
                CardRule()
                Text("Sin inventario inicial · se puede recibir después con una compra")
                    .font(.caption)
                    .foregroundStyle(Color.ds.faint)
                    .padding(.horizontal, DS.Space.s5)
                    .padding(.vertical, DS.Space.s4)
            }
        }
        .dsCardBackground()
        .animation(.default, value: createsStock)
    }

    private var minusButton: some View {
        stepButton("Quitar una unidad", systemImage: "minus") {
            focusedField = nil  // the rest of the card works without the keyboard
            viewModel.initialStock = max(0, (viewModel.initialStock ?? 0) - 1)
        }
        .disabled(!createsStock)
        .opacity(createsStock ? 1 : 0.35)
    }

    private var plusButton: some View {
        stepButton("Agregar una unidad", systemImage: "plus") {
            focusedField = nil  // the rest of the card works without the keyboard
            viewModel.initialStock = (viewModel.initialStock ?? 0) + 1
        }
    }

    /// The big number and "uds"; `udsWidth` nil lets "uds" take only its own width.
    private func quantityField(udsWidth: CGFloat?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            AmountField(value: $viewModel.initialStock, focus: $focusedField, field: .quantity,
                        alignment: .trailing, prompt: "0", clearable: false)
                .font(.largeTitle.monospaced().weight(.medium))
                .frame(width: quantityWidth)
                .accessibilityLabel("Inventario inicial, unidades")
            Text("uds")
                .font(.footnote)
                .foregroundStyle(Color.ds.ink2)
                .frame(width: udsWidth, alignment: .leading)
                .accessibilityHidden(true)
        }
    }

    private func quickAdds(_ amounts: [Int]) -> some View {
        ForEach(amounts, id: \.self) { n in
            BoardChip(title: "+\(n)", isOn: false, fills: true) {
                focusedField = nil  // the rest of the card works without the keyboard
                viewModel.initialStock = (viewModel.initialStock ?? 0) + n
            }
            .accessibilityLabel("Agregar \(n) unidades")
        }
    }

    /// With a quantity: where it goes, caducidad and lote, proveedor, and the lot's value at cost.
    @ViewBuilder
    private var stockDetails: some View {
        HStack(spacing: DS.Space.s3 + 1) {
            Label("Entra a \(authManager.currentLocation?.name ?? "esta sucursal")", systemImage: "mappin")
                .font(.caption)
                .foregroundStyle(Color.ds.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("+\(viewModel.initialStock ?? 0)")
                .font(.footnote.monospaced().weight(.semibold))
                .foregroundStyle(Color.ds.ok)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 34)
        .background(Color.ds.ok.opacity(0.07), in: .rect(cornerRadius: 9))
        .padding(.horizontal, DS.Space.s5)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)

        if LotScannerView.isSupported {
            CardRule()
            Button {
                focusedField = nil
                showLotScanner = true
            } label: {
                Label("Capturar caducidad y lote con la cámara", systemImage: "camera.viewfinder")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                    .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                    .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.ctl))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, DS.Space.s5)
            .padding(.top, 10)
            .padding(.bottom, 2)
        }
        CardRule().padding(.top, 8)
        // The board's two-column row: Caducidad | Lote, each cell tappable as a whole and tinted while active.
        rowLayout {
            MonthYearPicker(title: "Caducidad", value: $viewModel.expiryMonth.animation(), boardStyle: true)
            CardRule(vertical: !dynamicTypeSize.isAccessibilitySize)
            BoardCell("Lote · opcional", isActive: focusedField == .batchNumber) {
                TextField("Lote", text: $viewModel.batchNumber, prompt: Text("A2311"))
                    .font(.subheadline.monospaced())
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .frame(minHeight: 30)
                    .formField(.batchNumber, focus: $focusedField)
            }
            .contentShape(.rect)
            .onTapGesture { focusedField = .batchNumber }
        }
        .fixedSize(horizontal: false, vertical: true)
        CardRule()
        NavigationLink {
            SupplierPickerView(
                suppliers: $viewModel.suppliers,
                selectedSupplier: $viewModel.selectedSupplier
            )
        } label: {
            BoardCell("Proveedor") {
                HStack {
                    Text(viewModel.selectedSupplier?.name ?? "Elegir proveedor")
                        .foregroundStyle(viewModel.selectedSupplier == nil ? Color.ds.faint : Color.ds.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.ds.muted)
                }
                .frame(minHeight: 34)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Still focused when the picker opens, the price field takes focus back on return.
        .simultaneousGesture(TapGesture().onEnded { focusedField = nil })
        .accessibilityLabel("Proveedor")
        .accessibilityValue(viewModel.selectedSupplier?.name ?? "Sin proveedor")
        CardRule()
        HStack {
            Text("valor del lote a costo")
                .font(.caption)
                .foregroundStyle(Color.ds.faint)
            Spacer()
            Text(viewModel.lotValue)
                .font(.footnote.monospaced().weight(.medium))
                .foregroundStyle(Color.ds.ink)
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s4)
        .accessibilityElement(children: .combine)
    }

    /// The whole 44pt square takes the tap (the label carries the frame and shape; a frame applied outside a
    /// plain-style Button only hit-tests the glyph).
    private func stepButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
                .frame(width: DS.minTapSize, height: DS.minTapSize)
                .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.ctl))
                .contentShape(.rect(cornerRadius: DS.Radius.ctl))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(title)
    }

    // MARK: - Sucursales / Square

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
                        Text(availabilitySummary)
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
                switchRow("Vender en todas las sucursales",
                          note: viewModel.locationNote(stores: authManager.availableLocations.map(\.name),
                                                       current: authManager.currentLocation?.name),
                          isOn: $viewModel.soldAtAllLocations)
                CardRule()
                switchRow("Sincronizar con Square", note: viewModel.syncNote, isOn: $viewModel.syncToSquare)
            }
        }
        .dsCardBackground()
    }

    private var availabilitySummary: String {
        let stores = viewModel.soldAtAllLocations
            ? "Todas las sucursales"
            : "Solo \(authManager.currentLocation?.name ?? "esta sucursal")"
        return "\(stores) · \(viewModel.syncToSquare ? "Con Square" : "Sin Square")"
    }

    private func switchRow(_ title: String, note: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Color.ds.faint)
            }
        }
        .tint(Color.ds.sel)
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, 6)
        .frame(minHeight: 48)
    }

    // MARK: - Categoría | Subcategoría

    /// POST /products/categories is owner-only on the server.
    private var canAddCategory: Bool { authManager.isOwner }

    /// The boards' trailing "+" beside a select (32 x 44 pt, `muted`): icon-only, so it carries the label.
    /// A button next to the picker, not a picker tag: the pick never holds a "new" value to revert.
    private func newCategoryButton(_ title: String, parent: ProductCategory?, enabled: Bool = true) -> some View {
        Button {
            focusedField = nil
            newCategoryParent = parent
            addsCategory = true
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

    /// Quiet when the categories can't load: the product is created without one.
    @ViewBuilder
    private var categoryCard: some View {
        if let tree = viewModel.tree {
            let category = tree.categories.first { $0.id == viewModel.categoryPick }
            let subcategories = tree.subcategories(of: viewModel.categoryPick)
            let subcategory = subcategories.first { $0.id == viewModel.subcategoryPick }
            rowLayout {
                BoardCell("Categoría") {
                    HStack(spacing: DS.Space.s1) {
                        BoardMenu(label: "Categoría", value: category?.name ?? "Elegir", isPlaceholder: category == nil) {
                            Picker("Categoría", selection: $viewModel.categoryPick) {
                                Text("Sin categoría").tag("")
                                ForEach(tree.categories) { Text($0.name).tag($0.id) }
                            }
                        }
                        if canAddCategory {
                            newCategoryButton("Nueva categoría", parent: nil)
                        }
                    }
                }
                CardRule(vertical: !dynamicTypeSize.isAccessibilitySize)
                BoardCell("Subcategoría") {
                    HStack(spacing: DS.Space.s1) {
                        BoardMenu(label: "Subcategoría",
                                  value: subcategory?.name
                                    ?? (category == nil ? "Elige categoría" : subcategories.isEmpty ? "Sin subcategorías" : "Elegir"),
                                  isPlaceholder: subcategory == nil) {
                            Picker("Subcategoría", selection: $viewModel.subcategoryPick) {
                                Text("Elegir").tag("")
                                ForEach(subcategories) { Text($0.name).tag($0.id) }
                            }
                        }
                        .disabled(subcategories.isEmpty)
                        if canAddCategory {
                            newCategoryButton("Nueva subcategoría", parent: category, enabled: category != nil)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .dsCardBackground()
        }
    }

    // MARK: - SKU + Descripción

    private var skuAndDescriptionCard: some View {
        VStack(spacing: 0) {
            BoardCell("SKU · opcional") {
                TextField("SKU", text: $viewModel.sku, prompt: Text("Se genera automáticamente si queda vacío"))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .frame(minHeight: 30)
                    .formField(.sku, focus: $focusedField)
            }
            CardRule()
            BoardCell("Descripción · opcional") {
                TextField("Descripción", text: $viewModel.description,
                          prompt: Text("Uso, indicaciones o notas para el mostrador"), axis: .vertical)
                    .font(.footnote)
                    .lineLimit(3...6)
                    .formField(.description, focus: $focusedField)
            }
        }
        .dsCardBackground()
    }

    private var barcodeScanner: some View {
        NavigationStack {
            ProductBarcodeScanner { result in
                if case .success(let code) = result {
                    // A 14-digit read of an EAN-13 is saved as the 13 digits on the box.
                    viewModel.gtin = BarcodeLookup.newProductBarcode(code)
                }
                showScanner = false
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("Escanear código")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { showScanner = false }
                }
            }
        }
    }


    // MARK: - Photo

    /// 64pt, beside the name. A menu: take, choose, view or remove.
    private var photoButton: some View {
        Menu {
            if selectedImage != nil {
                Button("Ver foto", systemImage: "eye") {
                    photoFlow.step = .preview
                }
            }
            photoSourceItems
        } label: {
            Group {
                if let image = selectedImage {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    // The board's FOTO tile.
                    VStack(spacing: 5) {
                        Image(systemName: "camera")
                            .font(.title3)
                        Text("FOTO")
                            .font(.caption2.weight(.semibold))
                            .tracking(1.1)
                    }
                    .foregroundStyle(Color.ds.muted)
                }
            }
            .frame(width: 64, height: 64)
            .background(Color.ds.thumb)
            .clipShape(.rect(cornerRadius: DS.Radius.cardSm))
            .overlay {
                RoundedRectangle(cornerRadius: DS.Radius.cardSm)
                    .strokeBorder(Color.ds.line, lineWidth: 1)
            }
            .overlay {
                if isLiftingSubject {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.3), in: .rect(cornerRadius: DS.Radius.cardSm))
                }
            }
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(selectedImage != nil ? "Foto del producto" : "Agregar foto")
    }

    @ViewBuilder
    private var photoSourceItems: some View {
        if CameraPicker.isAvailable {
            Button("Tomar Foto", systemImage: "camera") {
                photoFlow.start(.camera)
            }
        }
        Button("Elegir de la Biblioteca", systemImage: "photo.on.rectangle") {
            photoFlow.start(.library)
        }
        if selectedImage != nil {
            Button("Eliminar Foto", systemImage: "trash", role: .destructive) {
                selectedImage = nil
                originalCroppedImage = nil
                liftedImage = nil
                backgroundRemoved = true
                // A reading still in flight would otherwise name the product from a removed photo.
                photoReadTask?.cancel()
                nameSuggestion = nil
                isReadingPhoto = false
            }
        }
    }

    /// The square photo, as the flow moves on to the preview (which shows a
    /// spinner until background removal ends).
    private func photoCropped(_ croppedImage: UIImage) {
        originalCroppedImage = croppedImage
        liftedImage = nil
        backgroundRemoved = true
        selectedImage = croppedImage
        readPhoto(croppedImage)
        Task {
            isLiftingSubject = true
            let lifted = await SubjectLifter.liftSubject(from: croppedImage)
            // Reference-identical result means lifting had no
            // effect (no clear subject, or it failed) — leave
            // the toggle hidden rather than offering a no-op.
            if lifted !== croppedImage {
                liftedImage = lifted
                selectedImage = lifted
            }
            isLiftingSubject = false
        }
    }

    /// Names the product from its photo: Apple Intelligence where the phone has
    /// it, else the label's text, else object + color. A new photo cancels the
    /// previous reading so a late answer can't overwrite the new one.
    private func readPhoto(_ image: UIImage) {
        photoReadTask?.cancel()
        nameSuggestion = nil
        // Reset here: the cancelled reading returns early without clearing it.
        isReadingPhoto = false
        // A crop can be CIImage-backed, with no cgImage of its own.
        guard let photo = image.cgImage
                ?? image.ciImage.flatMap({ CIContext().createCGImage($0, from: $0.extent) })
        else { return }
        isReadingPhoto = true
        photoReadTask = Task {
            let reading = await ProductPhotoReader.read(photo)
            let model = await ModelProductNamer.name(photo: photo, labelText: reading.lines.map(\.text))
            guard !Task.isCancelled else { return }
            isReadingPhoto = false
            if let name = PhotoNameSuggestion.best(model: model?.name, label: reading.labelName, object: reading.objectName) {
                switch PhotoNameSuggestion.action(currentName: viewModel.name, suggestion: name, autoFilled: autoFilledName) {
                case .fill(let name):
                    viewModel.name = name
                    autoFilledName = name
                case .suggest(let name): nameSuggestion = name
                case .none: break
                }
            }
            let presentation = PhotoNameSuggestion.presentation(vision: reading.presentation, model: model?.presentation)
            if let description = PhotoNameSuggestion.description(current: viewModel.description, presentation: presentation,
                                                                 autoFilled: autoFilledDescription) {
                viewModel.description = description
                autoFilledDescription = description
            }
        }
    }

    // MARK: - Actions

    private func submit() {
        guard !viewModel.isSubmitting, !viewModel.isDone else { return }
        if let first = viewModel.issues.first {
            attempts += 1
            // A bad scanned code is fixed in the field, not on the banner.
            if viewModel.issues.contains(.barcodeInvalid) { editsBarcode = true }
            // Focus scrolls the field into view (.formKeyboard) and opens its keyboard. Next update: the barcode
            // field may only now be replacing the banner.
            let target = field(for: first)
            Task { focusedField = target }
            AccessibilityNotification.Announcement(first.message).post()
            return
        }
        if let infoError {
            attempts += 1
            productInfoExpanded = true
            // Next update: the card's fields only exist once it's open. Focus scrolls to it (.formKeyboard).
            if let target = viewModel.productInfo.errorField { Task { focusedField = .info(target) } }
            AccessibilityNotification.Announcement(infoError).post()
            return
        }
        guard let locationId = authManager.currentLocation?.id else {
            viewModel.errorMessage = "No hay una sucursal seleccionada"
            viewModel.showError = true
            return
        }
        // Set before the Task runs, so a second tap can't slip in first.
        viewModel.isSubmitting = true
        focusedField = nil
        Task {
            await viewModel.createProduct(locationId: locationId, image: selectedImage,
                                          info: showsProductInfoCard ? viewModel.productInfo : nil)
        }
    }
}

// MARK: - Preview

#Preview {
    CreateProductView()
        .environmentObject(AuthManager.shared)
}
