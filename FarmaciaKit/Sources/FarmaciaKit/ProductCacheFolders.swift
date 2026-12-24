import Foundation

/// The product cache keeps one folder per store (its rows, scope and sync cursor), so a
/// store's stock and price can't show at another, and switching back is a delta.
public enum ProductCacheFolders {
    /// Unused this long, a store's copy is only taking up space (closed, or nobody here works there any more).
    static let unusedDays = 30

    /// Everything but letters, digits and "-" is escaped: the id can't leave the cache's folder.
    public static func name(locationId: String) -> String {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
        return locationId.addingPercentEncoding(withAllowedCharacters: safe) ?? "store"
    }

    /// Folder names to erase when `opening` one. Never that one, however old.
    public static func toErase(lastUsed: [String: Date], opening: String, now: Date) -> Set<String> {
        let limit = now.addingTimeInterval(-Double(unusedDays) * 86_400)
        return Set(lastUsed.filter { $0.key != opening && $0.value < limit }.keys)
    }

    /// Deltas alone never repair a row they missed, and the cache outlives sessions: once a week a store
    /// downloads everything again. A date ahead of `now` (moved clock) would otherwise never expire.
    public static func needsFullWalk(last: Date?, now: Date) -> Bool {
        guard let last, last <= now else { return true }
        return now.timeIntervalSince(last) > 7 * 86_400
    }
}
