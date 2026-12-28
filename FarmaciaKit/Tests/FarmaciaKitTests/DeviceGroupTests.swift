import Testing
@testable import FarmaciaKit

@Suite("Devices by store")
struct DeviceGroupTests {
    private func order(_ groups: [DeviceGroup<String>], current: String?) -> [String] {
        DeviceGroup.shown(groups) { $0 == current }.map(\.store)
    }
    private let groups = [DeviceGroup(store: "Oriente", devices: ["web"]), DeviceGroup(store: "Centro", devices: []),
                          DeviceGroup(store: "Lolita", devices: ["caja", "sim"])]

    @Test("the phone in use belongs to another store: that store goes first, and one without devices is left out")
    func currentFirst() {
        #expect(order(groups, current: "sim") == ["Lolita", "Oriente"])
    }

    @Test("an older server doesn't say which one is in use: the stores keep their order")
    func unknown() {
        #expect(order(groups, current: nil) == ["Oriente", "Lolita"])
    }
}
