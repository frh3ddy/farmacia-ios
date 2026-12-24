import Testing
@testable import FarmaciaKit

/// Taking a row out while its detail is open closes the detail, so the row leaves when the list is back.
struct DeferredRemovalsTests {
    @Test("a row that left the list waits until the list is shown again, and leaves once")
    func waits() {
        var removals = DeferredRemovals()
        removals.changed(id: "a", staysInList: false)
        #expect(removals.take() == ["a"])
        #expect(removals.take().isEmpty)
    }

    @Test("resumed and paused again before going back: the row stays")
    func undone() {
        var removals = DeferredRemovals()
        removals.changed(id: "a", staysInList: false)
        removals.changed(id: "a", staysInList: true)
        #expect(removals.take().isEmpty)
    }
}
