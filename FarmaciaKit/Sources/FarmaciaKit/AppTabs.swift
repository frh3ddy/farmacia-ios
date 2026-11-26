import Foundation

// MARK: - App Tabs
//
// The tab bar by role (S0, the canvas tab roots): owner and manager get five
// tabs, cashier and accountant four (no Inventario). A role this build doesn't
// know, or no session, gets the least.

public enum AppTab: String, Sendable, Hashable, CaseIterable {
    case inicio, productos, inventario, alertas, mas
}

public enum AppTabs {
    public static func visible(for role: StaffRole?) -> [AppTab] {
        switch role {
        case .owner, .manager: AppTab.allCases
        case .cashier, .accountant, .unknown, nil: AppTab.allCases.filter { $0 != .inventario }
        }
    }
}
