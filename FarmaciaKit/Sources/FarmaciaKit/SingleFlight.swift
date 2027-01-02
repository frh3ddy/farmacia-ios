import Foundation

// MARK: - Single Flight
//
// Coalesces concurrent calls into one in-flight operation: callers that arrive
// while it runs await the same result (or error). The next call after it ends
// starts a new one. Used for session refresh — the server rotates the token, so
// two refreshes racing with the same old token log the user out.

public actor SingleFlight<Value: Sendable> {
    private var current: (key: String?, task: Task<Value, Error>)?

    public init() {}

    /// Only calls with the same `key` share a flight: another session must not get this one's answer.
    public func run(for key: String? = nil, _ operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
        if let current, current.key == key { return try await current.task.value }

        let task = Task { try await operation() }
        current = (key, task)
        defer {
            // Waiters resume after the task ends; only clear our own flight, not a newer one.
            if current?.task == task { current = nil }
        }
        return try await task.value
    }
}
