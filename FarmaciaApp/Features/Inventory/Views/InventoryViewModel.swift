import Foundation
import FarmaciaKit
import os

// MARK: - Inventory ViewModel

@MainActor
class InventoryViewModel: ObservableObject {
    // MARK: - Published Properties
    @Published var suppliers: [Supplier] = []
    @Published var isSubmitting = false

    /// A failed receive or adjustment, shown inside its form (an alert on the
    /// screen behind can't present over the open sheet).
    @Published var saveError: String?
    var showSaveError: Bool {
        get { saveError != nil }
        set { if !newValue { saveError = nil } }
    }
    @Published var successMessage: String?
    @Published var showSuccess = false
    /// A Conteo general saved that Square didn't take; the host (detail screen, scanner) shows it.
    @Published var squareWarning: String?
    @Published var showsSquareWarning = false

    // MARK: - Dependencies
    private let apiClient = APIClient.shared

    // MARK: - Load Suppliers
    /// The list didn't load: the scanner's "Recibiendo de" says so, or its empty
    /// picker reads like there are no suppliers.
    @Published var suppliersFailed = false
    /// The load in flight: the scanner row and the receive form both ask for the
    /// list when a run starts, and share one request.
    private var suppliersLoad: Task<Void, Never>?

    func loadSuppliers() async {
        if let suppliersLoad { return await suppliersLoad.value }
        let load = Task {
            do {
                let response: SupplierListResponse = try await apiClient.request(endpoint: .listSuppliers)
                suppliers = response.data
                suppliersFailed = false
            } catch is CancellationError {
            } catch {
                // Suppliers are optional for a receiving: the forms still save without one
                suppliersFailed = true
                Logger.app.error("Failed to load suppliers: \(error)")
            }
        }
        suppliersLoad = load
        await load.value
        suppliersLoad = nil
    }

    // MARK: - Receive Inventory
    /// The form builds `request` once per receiving, so a retry reuses its clientRequestId.
    /// `.saved` carries the server's receiving (nil when the write was queued offline: it syncs later, nothing to undo yet).
    enum ReceiveResult: Equatable {
        case saved(receivingId: String?, receivedAt: Date?)
        case failed
    }

    func receiveInventory(_ request: ReceiveInventoryRequest) async -> ReceiveResult {
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let response: ReceivingCreateResponse = try await apiClient.request(
                endpoint: .receiveInventory,
                body: request
            )
            // The form's button shows the checkmark; an alert only when there's
            // something to read: Square didn't take the new stock.
            if let sync = response.data.squareSync, !sync.isSuccess {
                successMessage = response.message
                showSuccess = true
            }

            // Write-through: update cache with fresh product data from response
            if let updatedProduct = response.data.product {
                ProductCacheManager.shared.saveProduct(updatedProduct, from: request.locationId)
            }
            return .saved(receivingId: response.data.receiving.id, receivedAt: response.data.receiving.receivedAt)
        } catch {
            return report(SaveOutcome(error: error, fallback: "Error al recibir inventario")) == .saved
                ? .saved(receivingId: nil, receivedAt: nil) : .failed
        }
    }

    /// "Deshacer" a receiving made in the last hour. Never queued for later (OfflineReplay doesn't list it): it has
    /// to reach the server now, which decides if it's still allowed. The caller refreshes the product's stock.
    func reverseReceiving(id: String) async -> ReceivingReversalOutcome {
        do {
            let response: ReceivingReversalResponse = try await apiClient.request(endpoint: .reverseReceiving(receivingId: id))
            return ReceivingReversalOutcome(response: response)
        } catch {
            return ReceivingReversalOutcome(error: error, fallback: "No se pudo deshacer la recepción")
        }
    }

    // MARK: - Create Adjustment
    /// `clientRequestId` is the form's, kept across retries. `countedQuantity`
    /// (count correction only) lets the API derive the change from its own stock.
    /// `.costRequired` means the product has no cost on record: the form asks for one.
    func createAdjustment(
        type: AdjustmentType,
        productId: String,
        quantity: Int,
        countedQuantity: Int? = nil,
        unitCost: Double? = nil,
        locationId: String,
        reason: String?,
        notes: String?,
        clientRequestId: String
    ) async -> SaveOutcome {
        isSubmitting = true
        defer { isSubmitting = false }

        // Specific types have a quick endpoint that forces the sign; the rest go generic
        let quickEndpoint: APIEndpoint? = switch type {
        case .damage: .adjustmentDamage
        case .theft: .adjustmentTheft
        case .expired: .adjustmentExpired
        case .found: .adjustmentFound
        case .returnType: .adjustmentReturn
        case .countCorrection: .adjustmentCountCorrection
        case .writeOff: .adjustmentWriteOff
        default: nil
        }

        let body: Encodable = if quickEndpoint != nil {
            QuickAdjustmentRequest(
                locationId: locationId,
                productId: productId,
                quantity: quantity,
                countedQuantity: countedQuantity,
                unitCost: unitCost,
                reason: reason,
                notes: notes,
                syncToSquare: true,
                clientRequestId: clientRequestId
            )
        } else {
            CreateAdjustmentRequest(
                locationId: locationId,
                productId: productId,
                type: type.rawValue,
                quantity: quantity,
                reason: reason,
                notes: notes,
                unitCost: unitCost,
                effectiveDate: nil,
                adjustedBy: nil,
                syncToSquare: true,
                clientRequestId: clientRequestId
            )
        }

        do {
            let response: AdjustmentResponse = try await apiClient.request(
                endpoint: quickEndpoint ?? .createAdjustment,
                body: body
            )
            successMessage = response.message
            showSuccess = true
            return .saved
        } catch {
            return report(SaveOutcome(error: error, fallback: "Error al crear ajuste"))
        }
    }

    /// A count during a Conteo general: saved even when it matches the stock (it marks
    /// the product counted). The server derives the change under a lock.
    func recordOpeningCount(
        sessionId: String,
        productId: String,
        countedQuantity: Int,
        unitCost: Double?,
        clientRequestId: String,
        lots: [StockCountLot]?,
        locationId: String?,
        reason: String,
        notes: String
    ) async -> SaveOutcome {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let response: APIResponse<StockCountEntryResult> = try await apiClient.request(
                endpoint: .stockCountEntry(id: sessionId),
                body: StockCountEntryRequest(
                    productId: productId,
                    countedQuantity: countedQuantity,
                    unitCost: unitCost,
                    clientRequestId: clientRequestId,
                    lots: lots,
                    locationId: locationId,
                    reason: reason,
                    notes: notes
                )
            )
            if let warning = response.data?.squareWarning {
                squareWarning = warning
                showsSquareWarning = true
            }
            return .saved
        } catch {
            return report(SaveOutcome(error: error, fallback: "Error al guardar el conteo"))
        }
    }

    /// Shows a failed save's reason inside its form, and hands the outcome back.
    private func report(_ outcome: SaveOutcome) -> SaveOutcome {
        switch outcome {
        case .saved: break
        case .failed(let message), .costRequired(let message): saveError = message
        }
        return outcome
    }
}

// Note: ReceivingCreateResponse is defined in Inventory.swift
