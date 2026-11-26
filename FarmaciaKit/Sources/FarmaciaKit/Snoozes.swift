import Foundation

// MARK: - Snoozes (S21 step 7) — stub

public struct Snoozes: Codable, Equatable, Sendable {
    public init() {}
    public mutating func snooze(_ occurrenceId: String, now: Date) {}
    public func isHidden(_ occurrenceId: String, now: Date) -> Bool { false }
    public func wakeDate(of occurrenceId: String) -> Date? { nil }
    public mutating func prune(now: Date) {}
    public static func toast(for name: String) -> String { "" }
    public func visible<T>(_ items: [T], now: Date, id: (T) -> String) -> [T] { [] }
}
