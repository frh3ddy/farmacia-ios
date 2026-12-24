import SwiftUI

extension View {
    /// `refreshable` that always finishes. SwiftUI cancels the pull's own task when the refresh changes what's on
    /// screen (a loading flag is enough), so requests died halfway: cards vanished from Alertas, Inicio kept its old
    /// numbers and the product detail an empty gap. The work runs in its own task, which that cancel doesn't reach.
    func pullToRefresh(_ action: @escaping @MainActor () async -> Void) -> some View {
        refreshable { await Task { await action() }.value }
    }
}
