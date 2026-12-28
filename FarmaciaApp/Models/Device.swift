import Foundation

// MARK: - Device Type

enum DeviceType: String, Codable {
    case fixed = "FIXED"
    case mobile = "MOBILE"
    
    var displayName: String {
        switch self {
        case .fixed: return "POS Fijo"
        case .mobile: return "Dispositivo Móvil"
        }
    }
}

// MARK: - Device
