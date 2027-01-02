import SwiftUI

// MARK: - Loading State
//
// A single centered spinner + message, standing in for the many ad hoc
// `VStack { ProgressView(); Text(...) }` blocks scattered across feature
// screens with slightly different spacing/styling each time.

// MARK: - Empty / Unavailable State
//
// Thin wrapper around the native `ContentUnavailableView` (iOS 17+) so every
// screen gets the same title/icon/description/retry layout instead of
// hand-rolling its own VStack. Pass `retryAction` only when the empty state
// can be a load failure as well as a genuine empty result — screens that
// need to tell those two apart should pass a different `message` too.

struct AppEmptyStateView: View {
    let title: String
    let systemImage: String
    var message: String? = nil
    var retryAction: (() -> Void)? = nil

    var body: some View {
        if let retryAction {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
            } description: {
                if let message {
                    Text(message)
                }
            } actions: {
                Button("Reintentar", action: retryAction)
                    .inkProminent()
            }
        } else {
            ContentUnavailableView(
                title,
                systemImage: systemImage,
                description: message.map { Text($0) }
            )
        }
    }
}
