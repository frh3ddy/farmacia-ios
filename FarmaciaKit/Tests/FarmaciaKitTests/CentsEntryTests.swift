import Foundation
import Testing
@testable import FarmaciaKit

/// Nuevo producto's Costo / Precio fields (NewProduct.dc.html setCents / focusFor / showCents): cents fill from the
/// right; focusing a filled field makes it "fresh", and the first digit then starts a new amount.
struct CentsEntryTests {
    @Test("given digits typed into an empty field, should fill from the right as cents")
    func fillsFromTheRight() {
        var entry = CentsEntry(value: nil)
        entry.type("1")
        #expect(entry.display == "0.01")
        entry.type("0.012")
        #expect(entry.display == "0.12")
        entry.type("0.125")
        #expect(entry.display == "1.25")
        #expect(entry.value == Decimal(string: "1.25"))
    }

    @Test("given more than 7 digits, should keep the first 7; leading zeros dropped; grouping shown")
    func capsAndGroups() {
        var entry = CentsEntry(value: nil)
        entry.type("00123456789")
        #expect(entry.display == "12,345.67")
    }

    @Test("given a backspace, should drop the last cent digit")
    func backspace() {
        var entry = CentsEntry(value: 12.5)
        #expect(entry.display == "12.50")
        entry.type("12.5")
        #expect(entry.display == "1.25")
    }

    @Test("given a filled field focused, should be fresh; an empty one should not")
    func freshOnFocus() {
        var filled = CentsEntry(value: 20)
        filled.focus()
        #expect(filled.isFresh)
        var empty = CentsEntry(value: nil)
        empty.focus()
        #expect(!empty.isFresh)
    }

    @Test("given a fresh field, should start a new amount with the first digit typed")
    func freshReplaces() {
        var entry = CentsEntry(value: 20)
        entry.focus()
        entry.type("20.007")
        #expect(entry.display == "0.07")
        #expect(!entry.isFresh)
    }

    @Test("given a fresh field and a 0 or a deletion, should empty it", arguments: ["20.000", "20.0"])
    func freshZeroOrDelete(text: String) {
        var entry = CentsEntry(value: 20)
        entry.focus()
        entry.type(text)
        #expect(entry.display == "")
        #expect(entry.value == nil)
    }

    @Test("given blur or clear, should stop being fresh; clear empties")
    func blurAndClear() {
        var entry = CentsEntry(value: 20)
        entry.focus()
        entry.blur()
        #expect(!entry.isFresh)
        #expect(entry.display == "20.00")
        entry.focus()
        entry.clear()
        #expect(!entry.isFresh)
        #expect(entry.value == nil)
    }

    @Test("given only zeros typed, or a zero value, should hold $0.00: a gift's cost is 0, not missing")
    func zero() {
        var entry = CentsEntry(value: nil)
        entry.type("0")
        #expect(entry.display == "0.00")
        #expect(entry.value == 0)
        #expect(CentsEntry(value: 0).display == "0.00")
        entry.type("0.001")
        #expect(entry.display == "0.01")
    }

    @Test("given a value past the field's limit, should cap at the limit, never cut it to its leading digits")
    func capsLargeValues() {
        #expect(CentsEntry(value: 150_000).value == Decimal(string: "99999.99"))
        #expect(CentsEntry(value: 150_000).display == "99,999.99")
        #expect(CentsEntry(value: 1e30).value == Decimal(string: "99999.99"))  // no overflow trap
        #expect(CentsEntry(value: 99_999.99).value == Decimal(string: "99999.99"))
    }
}
