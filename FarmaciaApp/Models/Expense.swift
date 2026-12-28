import Foundation
import FarmaciaKit
import SwiftUI

// MARK: - Expense Type

enum ExpenseType: String, Codable, CaseIterable {
    case rent = "RENT"
    case utilities = "UTILITIES"
    case payroll = "PAYROLL"
    case insurance = "INSURANCE"
    case supplies = "SUPPLIES"
    case marketing = "MARKETING"
    case maintenance = "MAINTENANCE"
    case taxes = "TAXES"
    case bankFees = "BANK_FEES"
    case software = "SOFTWARE"
    case professional = "PROFESSIONAL"
    case other = "OTHER"
    
    var displayName: String {
        switch self {
        case .rent: return "Renta"
        case .utilities: return "Servicios"
        case .payroll: return "Nómina"
        case .insurance: return "Seguro"
        case .supplies: return "Insumos"
        case .marketing: return "Publicidad"
        case .maintenance: return "Mantenimiento"
        case .taxes: return "Impuestos"
        case .bankFees: return "Comisiones Bancarias"
        case .software: return "Software"
        case .professional: return "Servicios Profesionales"
        case .other: return "Otro"
        }
    }
    
    var icon: String {
        switch self {
        case .rent: return "building.2"
        case .utilities: return "bolt"
        case .payroll: return "person.3"
        case .insurance: return "shield"
        case .supplies: return "shippingbox"
        case .marketing: return "megaphone"
        case .maintenance: return "wrench"
        case .taxes: return "building.columns"
        case .bankFees: return "banknote"
        case .software: return "desktopcomputer"
        case .professional: return "briefcase"
        case .other: return "ellipsis.circle"
        }
    }
    
    /// Category identity color (not a status).
    var color: Color {
        switch self {
        case .rent: .blue
        case .utilities: .yellow
        case .payroll: .green
        case .insurance: .purple
        case .supplies: .orange
        case .marketing: .pink
        case .maintenance: .gray
        case .taxes: .red
        case .bankFees: .indigo
        case .software: .cyan
        case .professional: .mint
        case .other: .secondary
        }
    }
}

// MARK: - Expense

// MARK: - Expense Responses

// MARK: - Expense Types Response

// MARK: - Payment status
