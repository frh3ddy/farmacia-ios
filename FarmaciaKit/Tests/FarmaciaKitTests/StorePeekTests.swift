import Testing
@testable import FarmaciaKit

// Looking at another store's numbers without switching the app.
struct StorePeekTests {
    private let lolita = StorePeek.Store(id: "l", name: "Farmacia Lolita", role: .manager)
    private func oriente(_ role: StaffRole) -> StorePeek.Store { .init(id: "o", name: "Farmacia Oriente", role: role) }

    private func peek(there: StaffRole, selection: String?) -> StorePeek {
        StorePeek(current: lolita, available: [oriente(there), lolita], selection: selection, allowed: [.owner, .manager])
    }

    @Test("given nothing chosen, should show the app's store, listed first, with everything allowed")
    func ownStore() {
        let p = peek(there: .manager, selection: nil)
        #expect(p.stores.map(\.id) == ["l", "o"])
        #expect(p.shown?.id == "l")
        #expect(!p.isReadOnly)
        #expect(p.showsPicker)
    }

    @Test("given another store chosen, should show it read only")
    func otherStore() {
        let p = peek(there: .manager, selection: "o")
        #expect(p.shown?.id == "o")
        #expect(p.isReadOnly)
    }

    @Test("given a role there that may not open the screen, should not offer that store", arguments: [StaffRole.cashier, .accountant, .unknown])
    func roleThere(role: StaffRole) {
        let p = peek(there: role, selection: "o")
        #expect(!p.showsPicker)
        #expect(p.shown?.id == "l")
        #expect(!p.isReadOnly)
    }

    @Test("given the owner, should offer every store as owner, whatever role it lists")
    func owner() {
        let here = StorePeek.Store(id: "l", name: "Farmacia Lolita", role: .owner)
        let p = StorePeek(current: here, available: [here, oriente(.cashier)], selection: "o", allowed: [.owner])
        #expect(p.shown?.role == .owner)
        #expect(p.isReadOnly)
    }

    @Test("given a chosen store that is now the app's, should allow everything again")
    func switchedTo() {
        let p = StorePeek(current: oriente(.manager), available: [lolita, oriente(.manager)], selection: "o", allowed: [.manager])
        #expect(!p.isReadOnly)
    }

    @Test("given no store, should show none")
    func noStore() {
        let p = StorePeek(current: nil, available: [lolita], selection: "l", allowed: [.manager])
        #expect(p.shown == nil)
        #expect(!p.showsPicker)
    }

    @Test("given another store shown, should keep the role at the app's store for what belongs to no store")
    func homeRole() {
        let p = StorePeek(current: lolita, available: [oriente(.accountant)], selection: "o", allowed: [.manager, .accountant])
        #expect(p.shown?.role == .accountant)
        #expect(p.homeRole == .manager)
    }
}
