import Foundation

/// The dock above the tab bar on Productos (board `Productos`): downloading, offline or failed.
/// Up to date shows nothing.
public struct CatalogSyncStatus: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case syncing, offline, failed }

    public let kind: Kind
    public let text: String
    /// 0...1 while downloading and the total is known.
    public let progress: Double?

    public static func current(isConnected: Bool, failed: Bool, isDownloading: Bool,
                               done: Int, total: Int, lastSynced: Date?, now: Date) -> CatalogSyncStatus? {
        if !isConnected {
            let text = lastSynced.map { "Sin conexión · catálogo de \(age(now.timeIntervalSince($0))). La búsqueda sigue funcionando." }
                ?? "Sin conexión · el catálogo aún no se ha descargado."
            return CatalogSyncStatus(kind: .offline, text: text, progress: nil)
        }
        if failed {
            return CatalogSyncStatus(kind: .failed, text: "No se pudo sincronizar con Square", progress: nil)
        }
        guard isDownloading else { return nil }
        let known = total > 0 && done <= total
        let count = known ? "\(grouped(done)) de \(grouped(total))" : grouped(done)
        return CatalogSyncStatus(kind: .syncing, text: "Sincronizando catálogo · \(count)",
                                 progress: known ? Double(done) / Double(total) : nil)
    }

    private static func grouped(_ n: Int) -> String {
        n.formatted(.number.locale(Locale(identifier: "es_MX")))
    }

    /// "hace 10 min", also for the devices and the changes waiting to be sent.
    public static func age(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "hace un momento" }
        if minutes < 60 { return "hace \(minutes) min" }
        if minutes < 24 * 60 { return "hace \(minutes / 60) h" }
        let days = minutes / (24 * 60)
        return days == 1 ? "hace 1 día" : "hace \(days) días"
    }
}
