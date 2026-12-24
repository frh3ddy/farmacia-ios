import Foundation
import FarmaciaKit

// MARK: - Transfers (shipments)
//
// POST /transfers/batch, GET /transfers/shipments and POST /transfers/shipments/:id/receive
// all answer with this Shipment. Statuses stay Strings (`TransferStatus.title(raw:)`), so
// a value this app doesn't know doesn't fail the whole list.

struct Shipment: Decodable, Identifiable, Equatable, Hashable {
    struct Store: Decodable, Equatable {
        let id: String
        let name: String
    }

    let id: String
    let fromLocationId: String
    let toLocationId: String
    /// Received on send: nobody counted it on arrival.
    let receiveOnSend: Bool
    let shippedAt: Date?
    let shippedByName: String?
    let status: String
    let fromLocation: Store
    let toLocation: Store
    let transfers: [ShipmentTransfer]

    var isInTransit: Bool { status == TransferStatus.inTransit.rawValue }

    /// For `navigationDestination(item:)`.
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct ShipmentTransfer: Decodable, Identifiable, Equatable {
    struct ProductRef: Decodable, Equatable {
        let id: String
        let name: String
        let sku: String?
        let squareImageUrl: String?
    }

    struct Line: Decodable, Equatable {
        let id: String
        let quantity: Int
        let quantityReceived: Int?
        /// The lot it left from; nil on a server that doesn't send it yet.
        let sourceInventory: Lot?
    }

    struct Lot: Decodable, Equatable {
        let expiryDate: Date?
        let lotNumber: String?
    }

    /// Empty when the server didn't send them: no dates is not "sin caducidad".
    var lots: [ShippedLot] {
        lines.compactMap { line in line.sourceInventory.map { ShippedLot(quantity: line.quantity, expiry: $0.expiryDate, lotNumber: $0.lotNumber) } }
    }

    let id: String
    let productId: String
    let quantity: Int
    let status: String
    let squareSynced: Bool
    let squareSyncError: String?
    let product: ProductRef
    let lines: [Line]

    var isInTransit: Bool { status == TransferStatus.inTransit.rawValue }
}

struct ShipmentResponse: Decodable {
    let data: Shipment
}

struct ShipmentListResponse: Decodable {
    let data: [Shipment]
}
