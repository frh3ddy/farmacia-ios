import Foundation

// MARK: - Photo search benchmark
//
// `swift run scan-bench --photo-search <catalog.json> <queries>` (tasks/photo-search-epic.md,
// step 8). The catalog is a product export (CatalogRow); query photos end with the id
// of the product they show, after the last underscore ("IMG_5770_3f2a9c.HEIC").

public enum PhotoBench {
    public struct Result: Equatable, Sendable {
        public let expected: String
        /// Product ids, best first.
        public let ranked: [String]
        public init(expected: String, ranked: [String]) {
            self.expected = expected
            self.ranked = ranked
        }
    }

    /// The share of queries whose product is in the first `k`.
    public static func hitRate(_ results: [Result], top k: Int) -> Double {
        guard !results.isEmpty else { return 0 }
        let hits = results.filter { $0.ranked.prefix(k).contains($0.expected) }.count
        return Double(hits) / Double(results.count)
    }

    public static func expected(fromFilename name: String) -> String? {
        let stem = (name as NSString).deletingPathExtension
        guard let underscore = stem.lastIndex(of: "_") else { return nil }
        let product = String(stem[stem.index(after: underscore)...])
        return product.isEmpty ? nil : product
    }
}

extension PhotoBench {
    public struct CatalogRow: Decodable, Sendable {
        public let id: String
        public let name: String
        public let squareProductName: String?
        public let squareVariationName: String?
        public let squareImageUrl: String?
        public let sku: String?
        public let gtin: String?
        public let tracksInventory: Bool?
    }

    public struct Product: Equatable, Sendable {
        public let id: String
        public let name: String
        public let imageUrl: String?
    }

    /// The app's photo-search candidates: sin-código rows (`PhotoSearch.isSinCodigo`),
    /// named like a product row (`ProductName.full`, so variations tell apart).
    public static func sinCodigo(_ rows: [CatalogRow]) -> [Product] {
        rows.filter { PhotoSearch.isSinCodigo(sku: $0.sku, gtin: $0.gtin, tracksInventory: $0.tracksInventory) }
            .map { Product(id: $0.id,
                           name: ProductName.full(name: $0.name, item: $0.squareProductName, variation: $0.squareVariationName),
                           imageUrl: $0.squareImageUrl) }
    }
}
