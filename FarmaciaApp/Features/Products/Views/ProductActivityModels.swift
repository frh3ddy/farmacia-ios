import SwiftUI
import FarmaciaKit
import os

// MARK: - Product Activity Item (unified timeline model)

struct ProductActivityItem: Identifiable {
    enum ActivityKind {
        case receiving
        case adjustment(AdjustmentType)
    }
    
    let id: String
    let kind: ActivityKind
    let title: String
    let subtitle: String
    let date: Date
    let quantity: Int
    let icon: String
    let iconColor: Color
    
    var quantityDisplay: String {
        if quantity > 0 {
            return "+\(quantity)"
        }
        return "\(quantity)"
    }
    
    var quantityColor: Color {
        StockChange(quantity: quantity).tone.color
    }
}

// MARK: - Product Activity ViewModel

@MainActor
class ProductActivityViewModel: ObservableObject {
    @Published var receivings: [InventoryReceiving] = []
    @Published var adjustments: [InventoryAdjustment] = []
    @Published var isLoading = false
    /// The last load of each list failed. What loaded before stays on screen.
    @Published private(set) var receivingsFailed = false
    @Published private(set) var adjustmentsFailed = false

    /// What Movimientos shows: a list that never loaded is nil, so it's never "Sin movimientos".
    var movements: MovementList {
        MovementList(
            receivings: receivingsFailed && receivings.isEmpty ? nil : receivings.map {
                Movement(id: $0.id, kind: .receiving, quantity: $0.quantity, date: $0.receivedAt,
                         supplier: $0.supplier?.name, unitCost: $0.unitCost, totalCost: $0.totalCost)
            },
            adjustments: adjustmentsFailed && adjustments.isEmpty ? nil : adjustments.map {
                Movement(id: $0.id, kind: .adjustment($0.type), quantity: $0.quantity, date: $0.adjustedAt)
            }
        )
    }

    private let apiClient = APIClient.shared

    /// Combined and chronologically sorted activity for the product
    var combinedActivity: [ProductActivityItem] {
        var items: [ProductActivityItem] = []

        // Convert receivings
        for r in receivings {
            items.append(ProductActivityItem(
                id: "recv-\(r.id)",
                kind: .receiving,
                title: "Recibido \(Units.text(r.quantity))",
                subtitle: r.supplier?.name ?? r.invoiceNumber.map { "Factura: \($0)" } ?? r.formattedDate,
                date: r.receivedAt,
                quantity: r.quantity,
                icon: "arrow.down.circle.fill",
                iconColor: .blue
            ))
        }
        
        // Convert adjustments
        for a in adjustments {
            items.append(ProductActivityItem(
                id: "adj-\(a.id)",
                kind: .adjustment(a.type),
                title: "\(a.type.displayName)",
                subtitle: a.type.note(reason: a.reason, notes: a.notes) ?? DisplayDate.timestamp(a.adjustedAt),
                date: a.adjustedAt,
                quantity: a.quantity,
                icon: a.type.icon,
                iconColor: StockChange(quantity: a.quantity).tone.color
            ))
        }
        
        // Sort by date, newest first
        return items.sorted { $0.date > $1.date }
    }
    
    /// This store's activity only — without `locationId` the API gives an owner every store's rows.
    func loadActivity(productId: String, locationId: String) async {
        isLoading = true
        defer { isLoading = false }

        guard !Task.isCancelled else { return }

        // Load both in parallel
        async let receivingsResult: () = loadReceivings(productId: productId, locationId: locationId)
        async let adjustmentsResult: () = loadAdjustments(productId: productId, locationId: locationId)

        _ = await (receivingsResult, adjustmentsResult)
    }

    private func loadReceivings(productId: String, locationId: String) async {
        do {
            let response: ReceivingListResponse = try await apiClient.request(
                endpoint: .listReceivingsByProduct(productId: productId),
                queryParams: ["locationId": locationId]
            )
            receivings = response.data
            receivingsFailed = false
        } catch {
            receivingsFailed = !Task.isCancelled
            Logger.app.error("Failed to load product receivings: \(error)")
        }
    }

    private func loadAdjustments(productId: String, locationId: String) async {
        do {
            let response: AdjustmentListResponse = try await apiClient.request(
                endpoint: .adjustmentsByProduct(productId: productId),
                queryParams: ["locationId": locationId]
            )
            adjustments = response.data
            adjustmentsFailed = false
        } catch {
            adjustmentsFailed = !Task.isCancelled
            Logger.app.error("Failed to load product adjustments: \(error)")
        }
    }
}
