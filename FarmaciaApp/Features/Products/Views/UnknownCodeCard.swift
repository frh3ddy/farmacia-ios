import SwiftUI
import FarmaciaKit

// MARK: - Unknown Code Card
//
// Over the paused camera when a scanned code isn't in the catalog (board Escanear, "unknown"). The search field
// stays below it, for a product saved under another code. A cashier gets the code to show, not Nuevo producto.

struct UnknownCodeCard: View {
    let unknown: UnknownCode
    let onScanAgain: () -> Void
    let onCreate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Text(unknown.title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Label(unknown.code, systemImage: "barcode")
                    .font(.title3.monospaced())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5) // a code cut in two is hard to read out
                    .textSelection(.enabled)
                    .accessibilityLabel("Código \(unknown.code)")
                Text(unknown.hint)
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.muted)
            }
            // Side by side if they fit, else one under the other (large text).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.s) { buttons }
                VStack(spacing: DS.Spacing.s) { buttons }
            }
            .controlSize(.large)
        }
        .foregroundStyle(Color.ds.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.l)
        .background(Color.ds.card, in: .rect(cornerRadius: DS.Radius.l))
        .padding(.horizontal)
        .onAppear { AccessibilityNotification.Announcement("\(unknown.title). \(unknown.hint)").post() }
    }

    @ViewBuilder private var buttons: some View {
        if unknown.offersCreate {
            Button(action: onScanAgain) { Text("Escanear otro").frame(maxWidth: .infinity) }
                .buttonStyle(.bordered)
                .tint(Color.ds.ink)
            Button(action: onCreate) { Text("Dar de alta").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .tint(Color.ds.ink)
                .foregroundStyle(Color.ds.card)
        } else {
            Button(action: onScanAgain) { Text("Escanear otro").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .tint(Color.ds.ink)
                .foregroundStyle(Color.ds.card)
        }
    }
}
