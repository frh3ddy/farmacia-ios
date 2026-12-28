import Testing
@testable import FarmaciaKit

@Suite("Product description")
struct ProductDescriptionTests {
    @Test("a cashier doesn't see it: some have costs typed in", arguments: [
        (StaffRole.owner, true), (.manager, true), (.accountant, true), (.cashier, false), (.unknown, false)
    ])
    func whoSeesIt(role: StaffRole, sees: Bool) {
        #expect(ProductDescription.shown("Mx $ 124.86 agosto", name: "Deflazacort", role: role) == (sees ? "Mx $ 124.86 agosto" : nil))
    }

    @Test("nothing to show when it's empty or repeats the name", arguments: [nil, "", "Deflazacort"])
    func nothingNew(text: String?) {
        #expect(ProductDescription.shown(text, name: "Deflazacort", role: .owner) == nil)
    }

    @Test("nobody signed in sees nothing")
    func noRole() {
        #expect(ProductDescription.shown("Mx $ 124.86 agosto", name: "Deflazacort", role: nil) == nil)
    }
}
