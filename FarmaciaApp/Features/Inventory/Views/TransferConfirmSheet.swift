import SwiftUI
import FarmaciaKit

/// Before sending: what goes, what stays and how it arrives.
struct TransferConfirmSheet: View {
    let destination: String
    let lines: [TransferDraft.Line]
    let notes: [TransferSuggestion.Note]
    /// The previous send may have gone through.
    let warning: String?
    let sendTitle: String
    let send: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                Text("¿Enviar a \(destination)?")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.ds.ink)
                    .accessibilityAddTraits(.isHeader)
                // Over the products: a long list would hide them.
                if let warning { RowNote(text: warning, tone: .critical) }
                ForEach(notes, id: \.text) { RowNote(text: $0.text, tone: $0.tone) }
                VStack(spacing: 0) {
                    ForEach(lines) { line in
                        if line.id != lines.first?.id { CardRule() }
                        LabeledContent {
                            Text("\(line.quantity) \(line.quantity == 1 ? "ud" : "uds")").fontWeight(.semibold).monospacedDigit().foregroundStyle(Color.ds.ink)
                        } label: {
                            Text(line.name).foregroundStyle(Color.ds.ink2)
                        }
                        .font(.subheadline)
                        .padding(DS.Space.s5)
                    }
                }
                .dsCardBackground()
            }
            .padding(DS.Space.s6)
            .padding(.top, DS.Space.s4)
        }
        .background(Color.ds.card)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: DS.Space.s2) {
                Button { dismiss(); send() } label: {
                    Text(sendTitle)
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(Color.ds.card)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.card))
                }
                Button("Seguir editando") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.muted)
                    .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, DS.Space.s6)
            .padding(.vertical, DS.Space.s4)
            .background(Color.ds.card)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
