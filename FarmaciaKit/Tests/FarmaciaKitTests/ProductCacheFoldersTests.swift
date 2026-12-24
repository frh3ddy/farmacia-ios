import Foundation
import Testing
@testable import FarmaciaKit

/// Each store keeps its own cache folder, so switching back only syncs what changed.
struct ProductCacheFoldersTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func days(_ n: Double) -> Date { now.addingTimeInterval(-n * 86_400) }

    @Test("given two stores, should name two folders, the same one every time")
    func perStore() {
        let a = ProductCacheFolders.name(locationId: "f1931c0e-f2ad-484d-9b0a-57e8cd069ef0")
        #expect(a == "f1931c0e-f2ad-484d-9b0a-57e8cd069ef0")
        #expect(a != ProductCacheFolders.name(locationId: "norte"))
    }

    @Test("given an id with path characters, should stay one folder inside the cache", arguments: ["../x", "a/b", ".", ".."])
    func pathCharacters(id: String) {
        let name = ProductCacheFolders.name(locationId: id)
        #expect(!name.contains("/") && !name.contains("."))
        #expect(!name.isEmpty)
    }

    @Test("given a store not opened for over 30 days, should erase its copy and keep the recent ones")
    func unused() {
        let used = ["centro": days(0), "norte": days(29), "vieja": days(31)]
        #expect(ProductCacheFolders.toErase(lastUsed: used, opening: "centro", now: now) == ["vieja"])
    }

    @Test("given the store being opened was unused for months, should keep it: the sync catches it up")
    func openingOld() {
        #expect(ProductCacheFolders.toErase(lastUsed: ["centro": days(200)], opening: "centro", now: now).isEmpty)
    }

    @Test("given a full download within the week, should sync only what changed")
    func recentFullWalk() {
        #expect(!ProductCacheFolders.needsFullWalk(last: days(6.9), now: now))
    }

    @Test("given a full download over a week ago, or none recorded, should download it all again (heals a missed product)")
    func oldFullWalk() {
        #expect(ProductCacheFolders.needsFullWalk(last: days(7.1), now: now))
        #expect(ProductCacheFolders.needsFullWalk(last: nil, now: now))
    }

    @Test("given a date in the future (the phone's clock was moved), should download it all again")
    func clockMoved() {
        #expect(ProductCacheFolders.needsFullWalk(last: days(-2), now: now))
    }
}
