import SwiftUI
import FarmaciaKit

/// "Agregar proveedor", pushed from Costos y proveedores. The board draws only the button.
struct SupplierQuoteView: View {
    @Binding var suppliers: [Supplier]
    /// The cost of each supplier that already sells the product, by id.
    let listed: [String: Double]
    /// The picker's list, if the product page couldn't load it.
    let loadSuppliers: @MainActor () async -> Void
    let save: @MainActor (_ supplierId: String, _ cost: Double) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var supplier: Supplier?
    @State private var cost: Double?
    @State private var showsPicker = false
    @State private var isSaving = false
    @State private var message: String?
    @FocusState private var focus: Field?

    private enum Field { case cost }
    private var quote: SupplierQuote { SupplierQuote(supplierId: supplier?.id, cost: cost) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s5) {
                VStack(spacing: 0) {
                    Button { showsPicker = true } label: {
                        HStack {
                            Text("Proveedor").foregroundStyle(Color.ds.muted)
                            Spacer(minLength: DS.Space.s4)
                            Text(supplier?.name ?? "Elegir").fontWeight(.semibold).foregroundStyle(Color.ds.ink)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Color.ds.muted).accessibilityHidden(true)
                        }
                        .frame(minHeight: DS.minTapSize)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    CardRule()
                    HStack {
                        Text("Costo").foregroundStyle(Color.ds.muted)
                        Spacer(minLength: DS.Space.s4)
                        BoardMoneyField(title: "Costo", value: $cost, focus: $focus, field: .cost).fixedSize()
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, DS.Space.s5)
                .dsCardBackground()
                if let notice = quote.notice(listed: listed) { StatusLabel(notice, tone: .info).font(.caption) }
                Text("Guarda lo que te cobra por pieza sin recibir nada. No cambia las existencias, el costo vigente ni el preferido.")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                if let message { StatusLabel(message, tone: .critical).font(.footnote) }
                Button { Task { await submit() } } label: {
                    Text(isSaving ? "Guardando…" : "Guardar").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.ds.ink)
                .foregroundStyle(isSaving ? Color.ds.muted : Color.ds.card)
                .controlSize(.large)
                .disabled(isSaving)
            }
            .padding(DS.Space.s6)
        }
        .formKeyboard(focus: $focus, order: FocusOrder([.cost]))
        .background(Color.ds.paper)
        .navigationTitle("Agregar proveedor")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isSaving)
        .interactiveDismissDisabled(isSaving)
        .navigationDestination(isPresented: $showsPicker) {
            SupplierPickerView(suppliers: $suppliers, selectedSupplier: $supplier, allowsNone: false)
        }
        .task { if suppliers.isEmpty { await loadSuppliers() } }
        .onChange(of: supplier) { message = nil }
        .onChange(of: cost) { message = nil }
    }

    private func submit() async {
        focus = nil
        message = quote.missing
        guard !isSaving, message == nil, let supplier, let cost else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await save(supplier.id, cost)
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }
}
