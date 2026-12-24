import SwiftUI
import FarmaciaKit

/// The detail for a list that only knows the product's id (caducidades, dinero detenido).
struct AlertProductDestination: View {
    let productId: String
    let name: String
    @EnvironmentObject private var authManager: AuthManager
    @State private var product: Product?
    @State private var errorMessage: String?

    var body: some View {
        if let product {
            ProductDetailView(product: product)
        } else if let errorMessage {
            ContentUnavailableView {
                Label("No se pudo abrir", systemImage: "wifi.exclamationmark")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("Reintentar") { self.errorMessage = nil }
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.ds.paper)
                .task { await load() }
        }
    }

    private func load() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        do {
            let response: ProductDetailResponse = try await APIClient.shared.request(
                endpoint: .getProduct(id: productId), queryParams: ["locationId": locationId])
            product = response.data
        } catch {
            if NetworkError.isCancellation(error) { return }
            errorMessage = (error as? NetworkError)?.errorDescription ?? "Revisa la conexión e intenta de nuevo."
        }
    }
}
