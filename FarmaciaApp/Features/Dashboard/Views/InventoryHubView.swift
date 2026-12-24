import SwiftUI
import FarmaciaKit

// MARK: - Inventario tab (S0 D4)
//
// Until S13 draws the board, the Inventario tab is a plain list of the
// inventory screens that exist today. They moved here from Más (Sueltos,
// Transferencias) and Ajustes (Conteo inicial, owner). Only owner and manager
// get this tab (`AppTabs`).

struct InventoryHubView: View {
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var products = ProductsViewModel()
    @State private var scanEntry: ScanEntry?
    @State private var openedProduct: Product?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { scanEntry = .recibir } label: {
                        Label("Recibir", systemImage: "barcode.viewfinder")
                    }
                    Button { scanEntry = .conteo } label: {
                        Label("Contar", systemImage: "checklist")
                    }
                    NavigationLink {
                        TransfersView()
                    } label: {
                        Label("Traspasar", systemImage: "arrow.left.arrow.right")
                    }

                    NavigationLink {
                        GlobalActivityHistoryView()
                    } label: {
                        Label("Movimientos", systemImage: "clock.arrow.circlepath")
                    }

                    NavigationLink {
                        OpenBoxView()
                    } label: {
                        Label("Abrir caja", systemImage: "shippingbox")
                    }

                    NavigationLink {
                        SueltosView()
                    } label: {
                        Label("Sueltos", systemImage: "shippingbox.and.arrow.backward")
                    }
                }

                if authManager.isOwner {
                    OpeningCountSection()
                }
            }
            .navigationTitle("Inventario")
            .storeSwitcherToolbar()
            .fullScreenCover(item: $scanEntry) { entry in
                ScanFlowSheet(
                    lookup: { await products.lookup(code: $0, locationId: authManager.currentLocation?.id) },
                    canManageInventory: authManager.canManageInventory,
                    onOpen: { openedProduct = $0 },
                    onCreated: products.upsertProduct,
                    onStockChanged: { products.updateProduct($0) },
                    entry: entry
                )
            }
            .navigationDestination(item: $openedProduct) { ProductDetailView(product: $0) }
        }
    }
}

#Preview {
    InventoryHubView()
        .environmentObject(AuthManager.shared)
}
