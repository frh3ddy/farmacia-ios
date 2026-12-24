import Foundation

/// The empty card of Productos (board: `emptyTitle`): it names the search, or blames the filters when there is none.
public enum NoResults {
    public static func title(search: String) -> String {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "Nada con estos filtros" : "Sin resultados para «\(text)»"
    }
}
