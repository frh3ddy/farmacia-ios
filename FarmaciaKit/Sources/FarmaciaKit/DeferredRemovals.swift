/// Rows that no longer belong in a list whose detail is open. Removing the row then would
/// close the detail under the person, so they leave when the list is shown again.
public struct DeferredRemovals: Sendable {
    private var ids: Set<String> = []

    public init() {}

    public mutating func changed(id: String, staysInList: Bool) {
        if staysInList { ids.remove(id) } else { ids.insert(id) }
    }

    public mutating func take() -> Set<String> {
        defer { ids = [] }
        return ids
    }
}
