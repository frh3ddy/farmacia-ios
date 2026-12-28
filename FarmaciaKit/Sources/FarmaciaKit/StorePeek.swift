/// Which store a screen shows when the person looks at another one without switching the app.
/// Another store is read only: writing always happens in the app's store.
public struct StorePeek: Sendable, Equatable {
    public struct Store: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let role: StaffRole

        public init(id: String, name: String, role: StaffRole) {
            self.id = id
            self.name = name
            self.role = role
        }
    }

    /// The app's store first, then the others this person may read here.
    public let stores: [Store]
    public let shown: Store?

    /// - Parameters:
    ///   - allowed: the roles that may read this screen; asked of the role at each store, as the server does.
    public init(current: Store?, available: [Store], selection: String?, allowed: Set<StaffRole>) {
        guard let current else {
            (stores, shown) = ([], nil)
            return
        }
        // The server lets an owner read every store.
        let others = available.filter { $0.id != current.id }
            .map { current.role == .owner ? Store(id: $0.id, name: $0.name, role: .owner) : $0 }
            .filter { allowed.contains($0.role) }
        stores = [current] + others
        shown = stores.first { $0.id == selection } ?? current
    }

    /// The role at the app's store. The server asks this one for what belongs to no store (general expenses).
    public var homeRole: StaffRole? { stores.first?.role }
    public var showsPicker: Bool { stores.count > 1 }
    public var isReadOnly: Bool { shown?.id != stores.first?.id }
}
