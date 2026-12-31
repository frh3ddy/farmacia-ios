import SwiftUI
import FarmaciaKit

// MARK: - Supplier List
//
// The one supplier list: the pinned ones, Frecuentes and Todos, in SupplierOrder's order, and "Sin proveedor" last. The picker and the scanner's
// "¿De quién recibes?" show it, so a pin made in one is in the other. Swipe pins; holding a pinned one moves it.

struct SupplierList: View {
    let suppliers: [Supplier]
    /// Nil marks "Sin proveedor", unless nothing has been chosen yet.
    let selectedId: String?
    var hasChoice = true
    /// What "Sin proveedor" means on this screen.
    var noneDetail: String?
    var searchText = ""
    var allowsNone = true
    let pick: (Supplier?) -> Void

    /// This phone's pinned suppliers, ids in order.
    @AppStorage("proveedores.fijados") private var pinnedIds = ""

    private var pins: [String] { pinnedIds.split(separator: ",").map(String.init) }

    private var order: SupplierOrder {
        SupplierOrder(suppliers.map { .init(id: $0.id, name: $0.name, receivings: $0.receivings90d, lastReceived: $0.lastReceivedAt) }, pins: pins)
    }

    var body: some View {
        List {
            let order = order
            if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                let hint = "Desliza un proveedor para fijarlo arriba en este teléfono."
                if !order.pinned.isEmpty {
                    Section {
                        ForEach(order.pinned, id: \.self) { row($0) }
                            .onMove { pinnedIds = order.movingPins(from: $0, to: $1).joined(separator: ",") }
                    } header: {
                        title("Fijados")
                    } footer: {
                        Text(order.pinned.count > 1 ? "Mantén presionado para mover. Desliza para quitar el pin." : "Desliza para quitar el pin.")
                    }
                }
                if !order.mostUsed.isEmpty {
                    Section {
                        ForEach(order.mostUsed, id: \.self) { row($0) }
                    } header: {
                        title("Frecuentes")
                    } footer: {
                        if order.pinned.isEmpty { Text(hint) }
                    }
                }
                if !order.all.isEmpty {
                    Section {
                        ForEach(order.all, id: \.self) { row($0) }
                    } header: {
                        title("Todos")
                    } footer: {
                        if order.pinned.isEmpty, order.mostUsed.isEmpty { Text(hint) }
                    }
                }
            } else {
                ForEach(order.matches(searchText), id: \.self) { row($0) }
            }
            // Last: a real answer, but the rare one.
            if allowsNone, searchText.isEmpty {
                Section {
                    Button {
                        pick(nil)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Sin proveedor").foregroundStyle(Color.ds.ink)
                                if let noneDetail { Text(noneDetail).font(.caption).foregroundStyle(Color.ds.muted) }
                            }
                            Spacer()
                            if hasChoice && selectedId == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.ds.sel)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.ds.card)
                    .accessibilityAddTraits(hasChoice && selectedId == nil ? .isSelected : [])
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(Color.ds.paper)
        .overlay { if !searchText.isEmpty, order.matches(searchText).isEmpty { ContentUnavailableView.search(text: searchText) } }
    }

    private func title(_ text: String) -> some View {
        SectionHeader(text).textCase(nil).listRowInsets(EdgeInsets())
    }

    @ViewBuilder private func row(_ id: String) -> some View {
        if let supplier = suppliers.first(where: { $0.id == id }) {
            let isPinned = pins.contains(id)
            Button {
                pick(supplier)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(supplier.name)
                            .foregroundStyle(Color.ds.ink)

                        if let contactInfo = supplier.contactInfo {
                            Text(contactInfo)
                                .font(.caption)
                                .foregroundStyle(Color.ds.muted)
                        }
                    }

                    Spacer()

                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(Color.ds.muted)
                            .accessibilityLabel("Fijado")
                    }
                    if selectedId == id {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color.ds.sel)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.ds.card)
            .accessibilityAddTraits(selectedId == id ? .isSelected : [])
            .swipeActions {
                Button(isPinned ? "Quitar" : "Fijar", systemImage: isPinned ? "pin.slash" : "pin") {
                    withAnimation { pinnedIds = SupplierOrder.toggling(id, in: pins).joined(separator: ",") }
                }
                .tint(isPinned ? .gray : .blue) // the white label must read in dark mode too
            }
        }
    }
}
