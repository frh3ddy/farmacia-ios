import Foundation

// MARK: - Supplier Order
//
// The supplier picker's sections (Fredy, 2026-12-26): the ones pinned on this phone, the five with the
// most receivings at the store in 90 days, then everyone A to Z, complete.

public struct SupplierOrder: Sendable {
    public struct Supplier: Sendable {
        let id: String
        let name: String
        let receivings: Int?
        let lastReceived: Date?

        /// `receivings`: at the session's store in 90 days; nil with a server that doesn't send it.
        public init(id: String, name: String, receivings: Int?, lastReceived: Date?) {
            (self.id, self.name, self.receivings, self.lastReceived) = (id, name, receivings, lastReceived)
        }
    }

    /// Supplier ids, in order.
    public let pinned: [String]
    public let mostUsed: [String]
    public let all: [String]
    private let sorted: [Supplier]
    private let pins: [String]

    public init(_ suppliers: [Supplier], pins: [String]) {
        self.pins = pins
        sorted = suppliers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        all = sorted.map(\.id)
        let known = Set(all)
        pinned = pins.filter(known.contains)
        // Sorted from A to Z already: the index breaks the last tie.
        mostUsed = sorted.enumerated()
            .filter { ($0.element.receivings ?? 0) > 0 && !pins.contains($0.element.id) }
            .sorted { a, b in
                let x = (a.element.receivings ?? 0, a.element.lastReceived ?? .distantPast, -a.offset)
                let y = (b.element.receivings ?? 0, b.element.lastReceived ?? .distantPast, -b.offset)
                return x > y
            }
            .prefix(5).map(\.element.id)
    }

    /// Every word typed is in the name; names that start with it go first.
    public func matches(_ query: String) -> [String] {
        func fold(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let words = fold(query).split(separator: " ")
        guard let first = words.first else { return all }
        let found = sorted.filter { supplier in
            let name = fold(supplier.name)
            return words.allSatisfy { name.contains($0) }
        }
        return (found.filter { fold($0.name).hasPrefix(first) } + found.filter { !fold($0.name).hasPrefix(first) }).map(\.id)
    }

    public static func toggling(_ id: String, in pins: [String]) -> [String] {
        pins.contains(id) ? pins.filter { $0 != id } : pins + [id]
    }

    /// `List.onMove`'s offsets, over the pins on screen.
    public func movingPins(from offsets: IndexSet, to destination: Int) -> [String] {
        let moved = offsets.map { pinned[$0] }
        var rest = pinned.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        rest.insert(contentsOf: moved, at: destination - offsets.count(in: 0..<destination))
        return rest + pins.filter { !pinned.contains($0) }
    }
}
