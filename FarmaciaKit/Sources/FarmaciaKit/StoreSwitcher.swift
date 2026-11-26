import Foundation

// MARK: - Store Switcher
//
// The rows and copy of the sheet every tab root opens from its store name
// (S0, the boards' `swVals`): one radio row per store the employee can work
// in, with their role there, in the server's order.

public enum StoreSwitcher {
    public struct Location: Sendable, Equatable {
        public let id: String
        public let name: String
        public let role: StaffRole

        public init(id: String, name: String, role: StaffRole) {
            self.id = id
            self.name = name
            self.role = role
        }
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let roleLabel: String
        public let isSelected: Bool
    }

    public static func rows(locations: [Location], currentId: String?) -> [Row] {
        locations.map {
            Row(id: $0.id, name: $0.name, roleLabel: $0.role.displayName, isSelected: $0.id == currentId)
        }
    }

    public static func footer(locations: [Location], currentName: String) -> String {
        locations.count > 1
            ? "Toda la app cambia a la sucursal que elijas: listas, alertas y movimientos."
            : "Solo tienes acceso a \(currentName). El dueño da acceso a otras sucursales."
    }

    public static func accessibilityLabel(currentName: String) -> String {
        "Sucursal: \(currentName). Cambiar de sucursal"
    }
}
