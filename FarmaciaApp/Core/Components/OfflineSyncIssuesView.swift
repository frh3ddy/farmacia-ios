import SwiftUI
import FarmaciaKit

// MARK: - Offline Sync Issues
//
// Reviews writes the offline queue could not reconcile automatically (the
// server rejected the replay outright, or retries were exhausted) so nothing
// vanishes silently — the user decides to discard or handle it manually.

struct OfflineSyncIssuesView: View {
    let items: [QueuedRequest]
    var onRetry: (QueuedRequest) -> Void
    var onDismiss: (QueuedRequest) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                if items.isEmpty {
                    AppEmptyStateView(
                        title: "Todo sincronizado",
                        systemImage: "checkmark.circle",
                        message: "No hay cambios pendientes por revisar."
                    )
                } else {
                    VStack(spacing: DS.Space.s4) {
                        ForEach(items) { item in card(item) }
                    }
                    .padding(DS.Space.gutterList)
                }
            }
            .background(Color.ds.paper)
            .navigationTitle("Cambios sin sincronizar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }

    private func card(_ item: QueuedRequest) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            Text(item.summary)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
            if let lastError = item.lastError {
                Text(lastError)
                    .font(.footnote)
                    .foregroundStyle(Color.ds.ink2)
            }
            Text(CatalogSyncStatus.age(Date().timeIntervalSince(item.queuedAt)))
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
            HStack(spacing: DS.Space.s5) {
                Button("Reintentar") { onRetry(item) }
                    .foregroundStyle(Color.ds.ink)
                Button("Descartar", role: .destructive) { onDismiss(item) }
                    .foregroundStyle(Tone.critical.color)
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
            .frame(minHeight: DS.minTapSize)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s5)
        .dsCardBackground()
    }
}
