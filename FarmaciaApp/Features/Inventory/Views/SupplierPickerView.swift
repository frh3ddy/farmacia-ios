import SwiftUI
import FarmaciaKit

// MARK: - Supplier Picker View

/// Pushed from a form's Proveedor row (not a sheet): choosing a value inside a
/// form is a push, like Settings, so it can't race the form's own animations.
/// Picking or creating a supplier pops back.
struct SupplierPickerView: View {
    @Binding var suppliers: [Supplier]
    @Binding var selectedSupplier: Supplier?
    var allowsNone = true

    @Environment(\.dismiss) var dismiss
    @State private var searchText = ""
    @State private var showCreateSupplier = false
    @State private var newSupplierName = ""
    @State private var isCreating = false
    @State private var createError: String?

    /// This phone's pinned suppliers, ids in order.
    @AppStorage("proveedores.fijados") private var pinnedIds = ""

    private var pins: [String] { pinnedIds.split(separator: ",").map(String.init) }

    private var order: SupplierOrder {
        SupplierOrder(suppliers.map { .init(id: $0.id, name: $0.name, receivings: $0.receivings90d, lastReceived: $0.lastReceivedAt) }, pins: pins)
    }

    var body: some View {
        Group {
            if suppliers.isEmpty {
                ContentUnavailableView {
                    Label("Sin proveedores", systemImage: "building.2")
                } description: {
                    Text("Agrega el primero para asignarlo a este producto.")
                } actions: {
                    Button("Agregar proveedor") {
                        newSupplierName = searchText
                        showCreateSupplier = true
                    }
                }
            } else {
                List {
                    // A normal choice, not a clear button next to the chevron.
                    if allowsNone, searchText.isEmpty {
                        Button {
                            selectedSupplier = nil
                            dismiss()
                        } label: {
                            HStack {
                                Text("Sin proveedor")
                                    .foregroundStyle(.primary)
                                Spacer()
                                if selectedSupplier == nil {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedSupplier == nil ? .isSelected : [])
                    }

                    let order = order
                    if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                        let hint = "Desliza un proveedor para fijarlo arriba en este teléfono."
                        if !order.pinned.isEmpty {
                            Section {
                                ForEach(order.pinned, id: \.self) { row($0) }
                                    .onMove { pinnedIds = order.movingPins(from: $0, to: $1).joined(separator: ",") }
                            } header: {
                                Text("Fijados")
                            } footer: {
                                Text(order.pinned.count > 1 ? "Mantén presionado para mover. Desliza para quitar." : "Desliza para quitar.")
                            }
                        }
                        if !order.mostUsed.isEmpty {
                            Section {
                                ForEach(order.mostUsed, id: \.self) { row($0) }
                            } header: {
                                Text("Más usados")
                            } footer: {
                                if order.pinned.isEmpty { Text(hint) }
                            }
                        }
                        Section {
                            ForEach(order.all, id: \.self) { row($0) }
                        } header: {
                            Text("Todos")
                        } footer: {
                            if order.pinned.isEmpty, order.mostUsed.isEmpty { Text(hint) }
                        }
                    } else {
                        ForEach(order.matches(searchText), id: \.self) { row($0) }
                    }
                }
                .overlay { if !searchText.isEmpty, order.matches(searchText).isEmpty { ContentUnavailableView.search(text: searchText) } }
                .searchable(text: $searchText, prompt: "Buscar proveedores")
            }
        }
        .navigationTitle("Seleccionar Proveedor")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    newSupplierName = searchText
                    showCreateSupplier = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .alert("Nuevo Proveedor", isPresented: $showCreateSupplier) {
            TextField("Nombre del proveedor", text: $newSupplierName)
            Button("Cancelar", role: .cancel) {}
            Button("Crear") {
                Task { await createSupplier() }
            }
        }
        .alert("Error", isPresented: .constant(createError != nil)) {
            Button("OK") { createError = nil }
        } message: {
            Text(createError ?? "")
        }
        .disabled(isCreating)
    }

    @ViewBuilder private func row(_ id: String) -> some View {
        if let supplier = suppliers.first(where: { $0.id == id }) {
            let isPinned = pins.contains(id)
            Button {
                selectedSupplier = supplier
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(supplier.name)
                            .foregroundStyle(.primary)

                        if let contactInfo = supplier.contactInfo {
                            Text(contactInfo)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if selectedSupplier?.id == id {
                        Image(systemName: "checkmark")
                            .foregroundStyle(.tint)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selectedSupplier?.id == id ? .isSelected : [])
            .swipeActions {
                Button(isPinned ? "Quitar" : "Fijar", systemImage: isPinned ? "pin.slash" : "pin") {
                    withAnimation { pinnedIds = SupplierOrder.toggling(id, in: pins).joined(separator: ",") }
                }
                .tint(isPinned ? Color.ds.muted : Color.ds.sel)
            }
        }
    }

    private func createSupplier() async {
        let name = newSupplierName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }

        isCreating = true
        defer { isCreating = false }

        do {
            let response: CreateSupplierResponse = try await APIClient.shared.request(
                endpoint: .createSupplier,
                body: CreateSupplierRequest(name: name)
            )
            if let index = suppliers.firstIndex(where: { $0.id == response.supplier.id }) {
                suppliers[index] = response.supplier
            } else {
                suppliers.append(response.supplier)
            }
            selectedSupplier = response.supplier
            dismiss()
        } catch let error as NetworkError {
            createError = error.errorDescription ?? "No se pudo crear el proveedor"
        } catch {
            createError = error.localizedDescription
        }
    }
}
