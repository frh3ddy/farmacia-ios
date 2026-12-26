import Foundation

/// A supplier note as staff see it. The cutover wrote "Migrated from cutover <uuid>" on
/// every migrated supplier, and a receiving writes "Auto-created from receiving <uuid>" on a
/// new one (farmacia-ops); they stay in the database but aren't shown.
public enum SupplierNote {
    public static func display(_ note: String?) -> String? {
        guard let note else { return nil }
        var cleaned = note.replacingOccurrences(of: #"(\s*[·;,–-]\s*)?(((Migrated|Updated) from cutover|Auto-created from receiving) [0-9a-fA-F-]+|Auto-created from initial stock on product creation)"#,
                                                with: "", options: .regularExpression)
        // Separators left at the ends only when the phrase was removed ("-10% en caja" keeps its dash).
        let edges = cleaned == note ? CharacterSet() : CharacterSet(charactersIn: "·;,–-")
        cleaned = cleaned.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(edges))
        return cleaned.isEmpty ? nil : cleaned
    }
}
