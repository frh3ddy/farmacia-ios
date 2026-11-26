import Foundation

// MARK: - Staff Role
//
// An employee's role at a store, as the server sends it. A role this build
// doesn't know (the server added one) decodes as `.unknown` instead of failing
// the whole login or employee list, and gets the least access. App-only members
// (`color`, `icon`, permissions) stay in FarmaciaApp/Models/Employee.swift.

public enum StaffRole: Sendable, Hashable, CaseIterable {
    case owner
    case manager
    case cashier
    case accountant
    /// A role the server sent that this build doesn't know.
    case unknown

    /// The roles an owner can pick, in order. `.unknown` is never one of them.
    public static let allCases: [StaffRole] = [.owner, .manager, .cashier, .accountant]

    public init(rawValue: String) {
        self = Self.allCases.first { $0.rawValue == rawValue } ?? .unknown
    }

    public var rawValue: String {
        switch self {
        case .owner: "OWNER"
        case .manager: "MANAGER"
        case .cashier: "CASHIER"
        case .accountant: "ACCOUNTANT"
        case .unknown: "UNKNOWN"
        }
    }

    /// The role's name in the app (S0 D5): "Gerente" became "Encargado".
    public var displayName: String {
        switch self {
        case .owner: "Dueño"
        case .manager: "Encargado"
        case .cashier: "Cajero"
        case .accountant: "Contador"
        case .unknown: "Sin rol"
        }
    }
}

extension StaffRole: Codable {
    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
