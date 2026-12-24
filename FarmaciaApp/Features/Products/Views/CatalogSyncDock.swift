import FarmaciaKit
import SwiftUI

/// The board's dock above the tab bar: catalog download progress, offline, or failed with Reintentar.
struct CatalogSyncDock: View {
    let status: CatalogSyncStatus
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            HStack(spacing: DS.Space.s3) {
                Circle().fill(dot).frame(width: 8, height: 8)
                Text(status.text)
                    .font(.footnote)
                    .foregroundStyle(Color.ds.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if status.kind == .failed {
                    Button("Reintentar", action: onRetry)
                        .font(.footnote.bold())
                        .foregroundStyle(Color.ds.ink)
                        .buttonStyle(.bordered)
                        .frame(minHeight: DS.minTapSize)
                }
            }
            if let progress = status.progress {
                ProgressView(value: progress).tint(Tone.info.color)
            }
        }
        .padding(DS.Space.s5)
        .dsCardBackground()
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.bottom, DS.Space.s3)
    }

    private var dot: Color {
        switch status.kind {
        case .syncing: Tone.info.color
        case .offline: Tone.caution.color
        case .failed: Tone.critical.color
        }
    }
}
