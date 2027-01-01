import Foundation
import FarmaciaKit
import SwiftUI

// MARK: - Batch Detail Models
// Maps to: GET /inventory/reports/batch/:batchId

struct BatchConsumptionSale: Decodable {
    let saleId: String
    let squareId: String
    let saleDate: Date
    let itemQuantity: Int
    let itemPrice: String
}

struct BatchConsumptionAdjustment: Decodable {
    let adjustmentId: String
    let type: String
    let reason: String?
    let adjustedAt: Date
}

struct BatchConsumption: Decodable, Identifiable {
    let id: String
    let quantity: Int
    let unitCost: String
    let totalCost: String
    let consumedAt: Date
    let type: String  // "SALE", "ADJUSTMENT", "UNKNOWN"
    let sale: BatchConsumptionSale?
    let adjustment: BatchConsumptionAdjustment?
    
    var typeLabel: String {
        switch type {
        case "SALE": return "Venta"
        case "ADJUSTMENT": return adjustment.map { AdjustmentType.label($0.type) } ?? "Ajuste"
        default: return "Desconocido"
        }
    }
    
    var formattedTotalCost: String {
        ReportFormat.currency(totalCost)
    }
}

struct BatchReceivingDetail: Decodable {
    let id: String
    let batchNumber: String?
    let expiryDate: Date?
    let manufacturingDate: Date?
    let invoiceNumber: String?
    let supplierId: String?
    let supplierName: String?
    let receivedBy: String?
    let notes: String?
    let receivedAt: Date
}

struct BatchAdjustmentDetail: Decodable {
    let id: String
    let type: String
    let reason: String?
    let notes: String?
    let adjustedAt: Date
    let adjustedBy: String?
}

struct BatchDetail: Decodable {
    let batchId: String
    let productId: String
    let productName: String
    let productSku: String?
    let locationId: String
    let locationName: String
    let quantity: Int
    let unitCost: String
    let currentValue: String
    let receivedAt: Date
    let ageDays: Int
    let source: String?
    
    let originalQuantity: Int
    let totalConsumed: Int
    let remainingPercent: String
    
    /// The lot's own date (editable); `receiving.expiryDate` is what was typed when it came in.
    let expiryDate: Date?
    let receiving: BatchReceivingDetail?
    let adjustment: BatchAdjustmentDetail?
    let consumptions: [BatchConsumption]
    let consumptionCount: Int
    
    var formattedUnitCost: String {
        ReportFormat.currency(unitCost)
    }
    
    var formattedCurrentValue: String {
        ReportFormat.currency(currentValue)
    }
    
    var sourceLabel: String {
        BatchSource.label(source)
    }
}

struct BatchDetailResponse: Decodable {
    let success: Bool
    let data: BatchDetail
}
