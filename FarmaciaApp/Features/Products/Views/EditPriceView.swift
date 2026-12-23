import SwiftUI
import FarmaciaKit

// MARK: - Edit Price View
//
// On the form kit (tasks/design-system-epic.md): AmountField, .formKeyboard,
// Guardar → spinner while saving; Guardar's rule is PriceEditing.canSave.

struct EditPriceView: View {
    @EnvironmentObject var authManager: AuthManager
    @Environment(\.dismiss) var dismiss
    let product: Product
    var onUpdate: ((Product) -> Void)?
    /// Promoción: the price the field starts on (`PromotionPrice`); nil starts it empty.
    var suggestedPrice: Double?
    /// The detail's cost and when it was bought; falls back to the average cost.
    var cost: Double?
    var costDate: Date?

    // Starts on the suggested price (Promoción): the amount field reads its text once, from the starting value.
    @State private var newPrice: Double?
    @State private var syncToSquare = true
    /// The owner's "every store" switch: on unless turned off (tasks/price-all-locations-epic.md).
    @State private var everyStore = true
    @State private var isSubmitting = false
    @State private var showError = false
    @State private var errorMessage = ""

    init(product: Product, onUpdate: ((Product) -> Void)? = nil, suggestedPrice: Double? = nil,
         cost: Double? = nil, costDate: Date? = nil) {
        self.cost = cost
        self.costDate = costDate
        self.product = product
        self.onUpdate = onUpdate
        self.suggestedPrice = suggestedPrice
        _newPrice = State(initialValue: suggestedPrice)
    }

    private enum Field: Hashable { case price }
    @FocusState private var focusedField: Field?

    /// Owner, and a product sold at more than one store: the switch shows, starting on.
    private var canChooseStores: Bool {
        PriceEditing.appliesToAllLocations(isOwner: authManager.isOwner,
                                           soldOnlyAtLocationId: product.soldOnlyAtLocationId)
    }

    private var applyToAllLocations: Bool { canChooseStores && everyStore }

    private var canSave: Bool {
        PriceEditing.canSave(newPrice: newPrice, currentPrice: product.sellingPrice)
    }

    private var currentCost: Double? {
        authManager.canViewCosts ? cost ?? product.averageCost : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.m) {
                    priceCard
                    if let guardCase = PriceGuard.check(new: newPrice, current: product.sellingPrice, cost: currentCost) {
                        guardNote(guardCase)
                    }
                    if currentCost != nil {
                        costCard
                        suggestions
                    }
                    if canSave, let newPrice {
                        resultCard(newPrice)
                    }
                    if canChooseStores || product.hasSquareSync == true {
                        scopeCard
                    }
                    Text(PriceEditing.scopeNote(allLocations: applyToAllLocations, syncToSquare: syncToSquare,
                                                inSquare: product.hasSquareSync == true,
                                                storeName: authManager.currentLocation?.name ?? "esta sucursal",
                                                isOwner: authManager.isOwner))
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                        .padding(.horizontal, DS.Spacing.xs)
                }
                .padding(DS.Space.gutterDetail)
            }
            .background(Color.ds.paper)
            .disabled(isSubmitting)
            .navigationTitle("Editar precio")
            .navigationBarTitleDisplayMode(.inline)
            .formKeyboard(focus: $focusedField, order: FocusOrder([.price]))
            // The one thing to type: focus it as the sheet opens.
            .task { focusedField = .price }
            .interactiveDismissDisabled(isSubmitting)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("Editar precio")
                            .font(.headline)
                        Text(product.displayName)
                            .font(.caption)
                            .foregroundStyle(Color.ds.muted)
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }

                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        dismiss()
                    }
                    .disabled(isSubmitting)
                }

                ToolbarItem(placement: .confirmationAction) {
                    // While saving, the button becomes a spinner in its place.
                    if isSubmitting {
                        ProgressView()
                            .accessibilityLabel("Guardando")
                    } else {
                        Button("Guardar") {
                            Task {
                                await updatePrice()
                            }
                        }
                        .disabled(!canSave)
                    }
                }
            }
            .alert("No se pudo guardar", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
    }

    private func updatePrice() async {
        guard let price = newPrice,
              let locationId = authManager.currentLocation?.id else { return }
        
        isSubmitting = true
        
        do {
            let request = UpdatePriceRequest(
                sellingPrice: price,
                locationId: locationId,
                syncToSquare: syncToSquare,
                applyToAllLocations: applyToAllLocations
            )
            
            let response: APIResponse<UpdatePriceResponse> = try await APIClient.shared.request(
                endpoint: .updateProductPrice(id: product.id),
                body: request
            )
            
            let data = try response.requireData()
            onUpdate?(data.product)
            // Write-through: update cache with new price
            ProductCacheManager.shared.saveProduct(data.product)
            
            dismiss()
        } catch let error as NetworkError {
            errorMessage = error.errorDescription ?? "No se pudo actualizar el precio"
            showError = true
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
        
        isSubmitting = false
    }

    // MARK: - Cards

    private var priceCard: some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                CapLabel("Precio actual")
                Text(product.sellingPrice.map { ReportFormat.currency($0) } ?? "Sin precio")
                    .font(.title3.weight(.medium))
                    .monospaced()
                    .foregroundStyle(Color.ds.muted)
                    .frame(minHeight: DS.minTapSize)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                CapLabel("Nuevo precio · \(product.currency ?? "MXN")")
                HStack(spacing: 2) {
                    Text("$")
                        .foregroundStyle(Color.ds.muted)
                    TextField("0.00", value: $newPrice, format: .number.precision(.fractionLength(0...2)))
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .price)
                        .accessibilityLabel("Nuevo precio")
                }
                .font(.title3.weight(.medium))
                .monospaced()
                .frame(minHeight: DS.minTapSize)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .card()
    }

    private func guardNote(_ guardCase: PriceGuard) -> some View {
        let tone: Tone
        let title: String
        let detail: String
        switch guardCase {
        case .belowCost(let cost):
            tone = .critical
            title = "Debajo del costo vigente (\(ReportFormat.currency(cost)))"
            detail = "venderías con pérdida"
        case .farFromCurrent(let times, let higher):
            tone = .caution
            title = "\(ReportFormat.currency(newPrice ?? 0)) es \(times.formatted())× \(higher ? "el" : "menos que el") precio actual"
            detail = "revisa los decimales"
        }
        return Text("\(Text(title).bold()) · \(detail)")
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Spacing.m)
            .background(tone.color.opacity(0.1), in: .rect(cornerRadius: DS.Radius.card))
    }

    private var costCard: some View {
        VStack(spacing: DS.Spacing.s) {
            if let cost = currentCost {
                row("Costo vigente",
                    [ReportFormat.currency(cost), costDate.map { DisplayDate.shortDay($0) }].compactMap { $0 }.joined(separator: " · "))
                if let price = product.sellingPrice, let margin = PriceMargin(price: price, cost: cost) {
                    Divider()
                    row("Margen actual", marginText(margin), tone: margin.tone)
                }
            }
        }
        .card()
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            CardHeader(title: "Precio para un margen de") { EmptyView() }
            HStack(spacing: DS.Spacing.s) {
                ForEach([25.0, 30, 35], id: \.self) { percent in
                    if let cost = currentCost, let price = PriceSuggestion.price(cost: cost, marginPercent: percent) {
                        let isOn = newPrice == price
                        Button {
                            newPrice = price
                        } label: {
                            VStack(spacing: DS.Spacing.xxs) {
                                Text("$\(price.formatted(.number.grouping(.never)))")
                                    .font(.body.weight(.medium))
                                    .monospaced()
                                Text("\(Int(percent))%")
                                    .font(.caption.weight(.semibold))
                                    .opacity(0.72)
                            }
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .foregroundStyle(isOn ? Color.ds.card : Color.ds.ink)
                            .background(isOn ? Color.ds.ink : Color.ds.card, in: .rect(cornerRadius: DS.Radius.card))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            Text("Redondeado al peso siguiente sobre el costo vigente")
                .font(.caption2)
                .foregroundStyle(Color.ds.muted)
        }
        .padding(.top, DS.Spacing.s)
    }

    private func resultCard(_ price: Double) -> some View {
        VStack(spacing: DS.Spacing.s) {
            if let cost = currentCost, let margin = PriceMargin(price: price, cost: cost) {
                row("Margen nuevo", "\(marginText(margin)) por unidad", tone: margin.tone)
                Divider()
            }
            let change = price - (product.sellingPrice ?? 0)
            row("Cambio", (change >= 0 ? "+" : "−") + ReportFormat.currency(abs(change)))
        }
        .card()
    }

    private var scopeCard: some View {
        VStack(spacing: DS.Spacing.s) {
            if canChooseStores {
                Toggle("Aplicar en todas las sucursales", isOn: $everyStore)
            }
            if product.hasSquareSync == true {
                Toggle("Actualizar en Square", isOn: $syncToSquare)
            }
        }
        .font(.subheadline)
        .card()
    }

    private func marginText(_ margin: PriceMargin) -> String {
        "\(Int(margin.percent.rounded()))% · \(ReportFormat.currency(margin.perUnit))"
    }

    private func row(_ title: String, _ value: String, tone: Tone = .neutral) -> some View {
        LabeledContent {
            Text(value)
                .monospaced()
                .foregroundStyle(tone == .caution || tone == .critical ? tone.color : Color.ds.ink)
        } label: {
            Text(title)
                .foregroundStyle(Color.ds.muted)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
