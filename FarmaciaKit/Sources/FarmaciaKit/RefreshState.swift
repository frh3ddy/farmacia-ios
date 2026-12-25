import Foundation

/// How old a screen's figures are when it loads several apart and keeps the old ones on failure.
public struct RefreshState: Equatable, Sendable {
    public private(set) var hasFailed = false
    /// The last time everything loaded.
    private var completeAt: Date?

    public init() {}

    /// One result per load: nil was cancelled, so nothing is known.
    public mutating func finish(_ results: [Bool?], at date: Date = Date()) {
        guard !results.contains(nil) else { return }
        hasFailed = results.contains(false)
        if !hasFailed { completeAt = date }
    }

    public func note(time: (Date) -> String) -> String? {
        guard hasFailed else { return nil }
        return completeAt.map { "No se actualizó todo · hay datos de las \(time($0))" }
            ?? "Algunos datos no cargaron. Desliza hacia abajo para actualizar."
    }
}
