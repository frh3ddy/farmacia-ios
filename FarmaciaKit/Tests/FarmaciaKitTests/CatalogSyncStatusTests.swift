import Foundation
import Testing
@testable import FarmaciaKit

struct CatalogSyncStatusTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func status(connected: Bool = true, failed: Bool = false, syncing: Bool = false,
                done: Int = 0, total: Int = 0, ago: TimeInterval? = nil) -> CatalogSyncStatus? {
        CatalogSyncStatus.current(isConnected: connected, failed: failed, isDownloading: syncing,
                                  done: done, total: total, lastSynced: ago.map { now - $0 }, now: now)
    }

    @Test func upToDateShowsNothing() {
        #expect(status(ago: 60) == nil)
    }

    @Test func downloadingShowsProgress() {
        let s = status(syncing: true, done: 600, total: 3389)
        #expect(s?.text == "Sincronizando catálogo · 600 de 3,389")
        #expect(s?.progress == 600.0 / 3389.0)
        #expect(s?.kind == .syncing)
    }

    @Test func unknownOrStaleTotalDropsTheOfPart() {
        let s = status(syncing: true, done: 600, total: 0)
        #expect(s?.text == "Sincronizando catálogo · 600")
        #expect(s?.progress == nil)
        #expect(status(syncing: true, done: 700, total: 600)?.progress == nil)
    }

    @Test(arguments: [(30.0, "hace un momento"), (300.0, "hace 5 min"), (7_300.0, "hace 2 h"),
                      (90_000.0, "hace 1 día"), (260_000.0, "hace 3 días")])
    func offlineSaysHowOldTheCatalogIs(ago: TimeInterval, age: String) {
        let s = status(connected: false, failed: true, syncing: true, ago: ago)
        #expect(s?.text == "Sin conexión · catálogo de \(age). La búsqueda sigue funcionando.")
        #expect(s?.kind == .offline)
    }

    @Test func offlineWithoutACatalog() {
        #expect(status(connected: false)?.text == "Sin conexión · el catálogo aún no se ha descargado.")
    }

    @Test func failureOffersRetry() {
        let s = status(failed: true, ago: 60)
        #expect(s?.text == "No se pudo sincronizar con Square")
        #expect(s?.kind == .failed)
    }
}
