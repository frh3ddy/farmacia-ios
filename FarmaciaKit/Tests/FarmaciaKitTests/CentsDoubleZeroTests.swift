import Testing
@testable import FarmaciaKit

struct CentsDoubleZeroTests {
    @Test func completesThePesosWithTwoZeros() {
        var entry = CentsEntry(value: nil)
        entry.type("200")
        entry.doubleZero()
        #expect(entry.value == 200)
    }

    @Test func doesNothingOnAnEmptyOrFreshField() {
        var empty = CentsEntry(value: nil)
        empty.doubleZero()
        #expect(empty.digits == "")

        var fresh = CentsEntry(value: 12.5)
        fresh.focus()
        fresh.doubleZero()
        #expect(fresh.value == 12.5)
    }

    @Test func ignoredWhenItWouldNotFit() {
        var entry = CentsEntry(value: nil)
        entry.type("123456")
        entry.doubleZero()
        #expect(entry.digits == "123456")
    }
}
