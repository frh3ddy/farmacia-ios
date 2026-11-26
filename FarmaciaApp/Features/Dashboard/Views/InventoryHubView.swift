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

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        TransfersView()
                    } label: {
                        Label("Transferencias", systemImage: "arrow.left.arrow.right")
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
        }
    }
}

#Preview {
    InventoryHubView()
        .environmentObject(AuthManager.shared)
}
