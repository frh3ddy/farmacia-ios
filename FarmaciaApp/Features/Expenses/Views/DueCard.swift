import SwiftUI
import FarmaciaKit

// MARK: - Por pagar card (S21)
//
// "Por pagar" cap, rule, "{n} · {total}"; then one card of rows. Always "now": it
// doesn't follow the month arrows.

struct DueCard: View {
    let model: GastosViewModel

    var body: some View {
        switch model.due {
        case .loading:
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader("Por pagar")
                    .padding(.horizontal, DS.Space.gutterList - DS.Space.s1)
                SkeletonCard(rows: 2, hasFigure: true)
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader("Por pagar")
                    .padding(.horizontal, DS.Space.gutterList - DS.Space.s1)
                RetryCard(message: message) { Task { await model.loadDue() } }
                    .padding(.horizontal, DS.Space.gutterList)
            }
        case .loaded(let list):
            loaded(list)
        }
    }

    @ViewBuilder
    private func loaded(_ list: DueList) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                SectionHeader("Por pagar")
                if let text = list.header.text {
                    Text(text)
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(Color.ds.ink2)
                        .padding(.trailing, DS.Space.gutterList)
                        .padding(.bottom, DS.Space.s3)
                }
            }
            .padding(.leading, DS.Space.gutterList - DS.Space.s1)
            VStack(alignment: .leading, spacing: DS.Space.rowGap) {
                if list.showsSquareNotice {
                    SquareNotice { Task { await model.loadDue() } }
                }
                switch list.header.state {
                case .rows:
                    DSCardStack {
                        ForEach(list.rows) { row in
                            DueRowView(row: row, isReadOnly: model.isReadOnly, pay: { model.openPay(row.id) }, snooze: { Task { await model.snooze(row.id) } })
                            if row.id != list.rows.last?.id { Divider().overlay(Color.ds.line) }
                        }
                    }
                case .addFixedExpenses where model.isReadOnly:
                    DSCard {
                        Text("Sin gastos fijos registrados").font(.subheadline).foregroundStyle(Color.ds.muted)
                    }
                case .addFixedExpenses:
                    // S23: opens Recurrentes (its empty state has the quick picks).
                    NavigationLink { RecurrentesView() } label: {
                        DSCard {
                            VStack(alignment: .leading, spacing: DS.Space.s2) {
                                Text("Agrega tus gastos fijos").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                                Text("Renta, luz, internet y nómina: aquí verás cuáles vencen y los pagarás con un toque.")
                                    .font(.footnote).foregroundStyle(Color.ds.muted)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                case .nothingDue:
                    DSCard {
                        Label("Nada por pagar en los próximos 30 días", systemImage: "checkmark.circle")
                            .font(.subheadline).foregroundStyle(Color.ds.muted)
                    }
                }
            }
            .padding(.horizontal, DS.Space.gutterList)
        }
    }
}

/// Rows in one card, hairline between them.
struct DSCardStack<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }.dsCardBackground()
    }
}

private struct DueRowView: View {
    let row: DueRow
    let isReadOnly: Bool
    let pay: () -> Void
    let snooze: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(alignment: .top, spacing: DS.Space.s5) {
                BadgeIcon(text: ExpenseFormat.initials(row.name), general: row.isGeneral)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Label(row.whenText, systemImage: row.whenTone.systemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(row.whenTone.color)
                    if !row.meta.isEmpty {
                        Text(row.meta).font(.caption).foregroundStyle(Color.ds.muted)
                    }
                    if let note = row.note {
                        Text(note).font(.caption).foregroundStyle(Color.ds.muted)
                    }
                }
                Spacer(minLength: DS.Space.s3)
                VStack(alignment: .trailing, spacing: DS.Space.s2) {
                    Text(row.amountText)
                        .font(row.amountIsMuted ? .subheadline : .subheadline.monospaced().weight(.semibold))
                        .foregroundStyle(row.amountIsMuted ? Color.ds.muted : Color.ds.ink)
                    action
                }
            }
            ForEach(Array(row.subLines.enumerated()), id: \.offset) { _, line in
                HStack {
                    Text(line.text).font(.caption).foregroundStyle(Color.ds.ink2)
                    Spacer()
                    Text(line.amountText).font(.caption.monospaced()).foregroundStyle(Color.ds.ink2)
                }
                .padding(.leading, 32 + DS.Space.s5)
            }
        }
        .padding(DS.Space.s5)
        .frame(minHeight: DS.minTapSize)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var action: some View {
        switch row.action {
        case .pay where isReadOnly:
            EmptyView()
        case .pay:
            HStack(spacing: DS.Space.s3) {
                Button("Recordarme mañana", systemImage: "bell", action: snooze)
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Color.ds.muted)
                    .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize)
                Button("Pagar", action: pay)
                    .buttonStyle(.borderedProminent)
                    .tint(Color.ds.ink)
                    .foregroundStyle(Color.ds.paper)
                    .frame(minHeight: DS.minTapSize)
                    .accessibilityLabel("Pagar \(row.name)")
            }
        case .auto:
            Text("Pago automático").font(.caption.weight(.semibold)).foregroundStyle(Color.ds.muted)
        case .closesSunday:
            Text("Se paga al cerrar el domingo").font(.caption.weight(.semibold)).foregroundStyle(Color.ds.muted)
                .multilineTextAlignment(.trailing)
        case .none:
            EmptyView()
        }
    }
}

/// The round-cornered initials icon from the board (`.ico`); general bills get the sel tint.
struct BadgeIcon: View {
    let text: String
    var general = false

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(general ? Color.ds.sel : Color.ds.ink2)
            .frame(width: 32, height: 32)
            .background(general ? Color.ds.sel.opacity(0.15) : Color.ds.line2, in: .rect(cornerRadius: 9))
            .accessibilityHidden(true)
    }
}

private struct SquareNotice: View {
    let retry: () -> Void

    var body: some View {
        DSCard {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                Label("Nómina no disponible", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Tone.caution.color)
                Text("No pudimos leer las horas de Square. Los demás gastos sí están al día.")
                    .font(.footnote).foregroundStyle(Color.ds.muted)
                Button("Reintentar", action: retry).font(.footnote.weight(.semibold))
                    .frame(minHeight: DS.minTapSize, alignment: .leading)
            }
        }
    }
}

struct RetryCard: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        DSCard {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                Label(message, systemImage: "wifi.exclamationmark")
                    .font(.subheadline).foregroundStyle(Color.ds.ink)
                Button("Reintentar", action: retry).font(.subheadline.weight(.semibold))
                    .frame(minHeight: DS.minTapSize, alignment: .leading)
            }
        }
    }
}
