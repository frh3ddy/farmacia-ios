import SwiftUI
import FarmaciaKit

/// Faltan, Margen bajo and Pausados: the server's ranked product lists, one section each.
struct AlertProductsView: View {
    let title: String
    let intro: String
    let lists: [AlertList]
    @State private var refreshes = 0

    /// Opened from Alertas and from Ganancia in Resultados.
    static var lowMargin: AlertProductsView {
        AlertProductsView(title: AlertsOverview.List.lowMargin.title,
                          intro: "Ganan menos de lo que pide la sucursal, con el costo promedio de lo que tienes. Cambia el precio desde el producto.", lists: [.lowMargin])
    }

    var body: some View {
        AlertListScreen(title: title, intro: intro, reload: { refreshes += 1 }) {
            ForEach(lists, id: \.self) { list in
                AlertProductsSection(list: list, isOnlyList: lists.count == 1, refreshes: refreshes)
            }
        }
    }
}

private struct AlertProductsSection: View {
    let list: AlertList
    let isOnlyList: Bool
    let refreshes: Int
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = AlertListViewModel()
    /// The last pull already served: coming back from a product must not start the list over.
    @State private var served = 0

    private var header: String { list == .out ? "Sin stock" : "Con poco" }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if !viewModel.rows.isEmpty {
                // Alone, it would repeat the title.
                if isOnlyList {
                    Color.clear.frame(height: DS.Space.s6)
                } else {
                    SectionHeader(header)
                }
                LazyVStack(spacing: 0) {
                    ForEach(viewModel.rows) { product in
                        if product.id != viewModel.rows.first?.id { Divider() }
                        NavigationLink {
                            ProductDetailView(product: product, onProductUpdated: { viewModel.update($0) },
                                              onProductArchived: { viewModel.remove(id: $0) }, onProductMerged: { viewModel.remove(id: $0) })
                        } label: { row(product) }
                            .buttonStyle(.plain)
                            .task { await viewModel.loadMore(after: product) }
                    }
                }
                .dsCardBackground()
            }
            if let message = viewModel.errorMessage {
                StatusLabel(message, tone: .critical)
                    .padding(.top, DS.Space.s6)
            } else if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(DS.Space.s6)
            } else if viewModel.rows.isEmpty {
                if isOnlyList {
                    ContentUnavailableView("No hay productos en esta lista", systemImage: "checkmark.circle")
                } else {
                    SectionHeader(header)
                    Text("Ninguno por ahora.")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
            }
        }
        .task(id: refreshes) {
            guard let locationId = authManager.currentLocation?.id else { return }
            let force = refreshes != served
            served = refreshes
            await viewModel.show(list, locationId: locationId, force: force)
        }
    }

    private func row(_ product: Product) -> some View {
        let line = AlertProductLine(list: list, alert: product.stockAlert, stock: product.totalInventory ?? 0,
                                    price: product.sellingPrice, cost: product.averageCost)
        return AlertItemRow(name: product.displayName, detail: line.detail, figure: line.figure, figureNote: line.figureNote,
                            figureColor: line.tone == .neutral ? Color.ds.muted : line.tone.color)
    }
}
