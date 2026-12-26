import Foundation

// MARK: - Unit Cost
//
// The one cost per unit the product detail shows, and that its margin uses: what was last paid.
// That's the supplier of the newest purchase, whoever is marked as preferred; a quoted price
// (saved without receiving) never counts. Without anything paid: the average cost of stock on
// hand. Carries its provenance so the screen can say where the number came from.
public struct UnitCost: Equatable, Sendable {
    /// One row of a supplier's cost history.
    public struct Record: Equatable, Sendable {
        public let cost: Double
        public let date: Date
        let source: String

        public init(cost: Double, date: Date, source: String) {
            self.cost = cost
            self.date = date
            self.source = source
        }

        /// Corrections and migrated costs were paid too.
        public var isPaid: Bool { source != "QUOTE" }
        var isPurchase: Bool { source == "INVENTORY_UPDATE" }
    }

    public struct Supplier: Equatable, Sendable {
        public let id: String
        public let name: String
        public let cost: Double
        public let isPreferred: Bool
        /// False: only its history is left.
        let isListed: Bool
        let records: [Record]

        public init(id: String, name: String, cost: Double, isPreferred: Bool, isListed: Bool = true, records: [Record] = []) {
            self.id = id
            self.name = name
            self.cost = cost
            self.isPreferred = isPreferred
            self.isListed = isListed
            self.records = records.sorted { $0.date > $1.date }
        }

        var paid: [Record] { records.filter(\.isPaid) }
        /// Its last purchase, then its newest record, then being preferred.
        fileprivate var recency: (Date, Date, Int) {
            (records.first(where: \.isPurchase)?.date ?? .distantPast, paid.first?.date ?? .distantPast, isPreferred ? 1 : 0)
        }
    }

    public enum Source: Equatable, Sendable {
        case supplier(name: String, lastPurchase: Date?)
        case average
    }

    public let cost: Double
    public let source: Source
    /// The picked supplier is the cheapest of two or more.
    public let isBestPrice: Bool
    /// More than one supplier: a list to open. With one, it's already on screen.
    public let showsAllSuppliers: Bool

    /// What the same supplier was paid before.
    public let previousCost: Double?

    public static func pick(suppliers: [Supplier], averageCost: Double?) -> UnitCost? {
        // One without any history (older data): its cost is all there is.
        let unrecorded = suppliers.filter { $0.isListed && $0.records.isEmpty }
        guard let picked = suppliers.filter({ !$0.paid.isEmpty }).max(by: { $0.recency < $1.recency })
            ?? unrecorded.first(where: \.isPreferred) ?? unrecorded.first
        else {
            return averageCost.map { UnitCost(cost: $0, source: .average, isBestPrice: false, showsAllSuppliers: !suppliers.isEmpty, previousCost: nil) }
        }
        let cost = picked.paid.first?.cost ?? picked.cost
        let others = suppliers.filter { $0.id != picked.id && $0.isListed }
        return UnitCost(
            cost: cost,
            source: .supplier(name: picked.name, lastPurchase: picked.paid.first?.date),
            isBestPrice: !others.isEmpty && others.allSatisfy { cost <= $0.cost },
            showsAllSuppliers: !others.isEmpty || !picked.isListed,
            previousCost: picked.paid.dropFirst().first?.cost
        )
    }
}
