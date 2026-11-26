import Testing
@testable import FarmaciaKit

struct AppTabsTests {
    @Test("given owner or manager, should be the five tabs in board order", arguments: [StaffRole.owner, .manager])
    func fiveTabs(role: StaffRole) {
        #expect(AppTabs.visible(for: role) == [.inicio, .productos, .inventario, .alertas, .mas])
    }

    @Test("given cashier or accountant, should be the four without Inventario", arguments: [StaffRole.cashier, .accountant])
    func fourTabs(role: StaffRole) {
        #expect(AppTabs.visible(for: role) == [.inicio, .productos, .alertas, .mas])
    }

    @Test("given .unknown or no session, should be the four without Inventario (least access)", arguments: [StaffRole.unknown, nil])
    func leastAccess(role: StaffRole?) {
        #expect(AppTabs.visible(for: role) == [.inicio, .productos, .alertas, .mas])
    }
}
