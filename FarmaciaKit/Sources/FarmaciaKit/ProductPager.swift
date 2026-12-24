import Foundation

// MARK: - Product Pager
//
// The quick sheet over Productos pages through the list that is on screen: ‹ 3 de 12 ›.
// A product that isn't in that list (just created, opened from Recientes after a search)
// has no position and nothing to page to.

public struct ProductPager: Sendable, Equatable {
    private let ids: [String]
    private let index: Int?

    public init(ids: [String], current: String) {
        self.ids = ids
        self.index = ids.firstIndex(of: current)
    }

    /// "3 de 12", nil when the product isn't in the list.
    public var position: String? {
        index.map { "\($0 + 1) de \(ids.count)" }
    }

    public var previous: String? {
        guard let index, index > 0 else { return nil }
        return ids[index - 1]
    }

    public var next: String? {
        guard let index, index < ids.count - 1 else { return nil }
        return ids[index + 1]
    }
}

// MARK: - Outside the chip

/// "1 más fuera de Vencidos": under a search with a chip on, how many matches the chip hides.
/// Both a search and a chip are needed; a chip alone is just its own list.
public enum OutsideChipNote {
    public static func make(search: String, chipLabel: String?, matchesWithoutChip: Int, matchesWithChip: Int) -> String? {
        guard let chipLabel, !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let hidden = matchesWithoutChip - matchesWithChip
        return hidden > 0 ? "\(hidden) más fuera de \(chipLabel)" : nil
    }
}

/// The quick sheet's pace line under a store: "normalmente 20 · 17/mes". Only what the server knows.
public enum StorePace {
    public static func text(typical: Int?, perDay: Double?) -> String? {
        var parts: [String] = []
        if let typical, typical > 0 { parts.append("normalmente \(typical)") }
        if let perDay, Int((perDay * 30).rounded()) > 0 { parts.append("\(Int((perDay * 30).rounded()))/mes") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
