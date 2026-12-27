import SwiftUI
import FarmaciaKit

// MARK: - Month section (S21)
//
// "Noviembre 2026" with arrows, the totals card, the general sentence, the chips
// and the rows. Each amount is the row's share of the month, not the whole expense.

struct MonthSection: View {
    let model: GastosViewModel
    @Binding var chip: ExpenseMonth.Chip
    let edit: (ExpenseMonth.Row) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader("Gastos del mes")
                .padding(.horizontal, DS.Space.gutterList - DS.Space.s1)
            VStack(alignment: .leading, spacing: DS.Space.rowGap) {
                switch model.monthLoad {
                case .loading:
                    SkeletonCard(rows: 4, hasFigure: true)
                case .failed(let message):
                    RetryCard(message: message) { Task { await model.loadMonth() } }
                case .loaded(let month):
                    loaded(month)
                }
            }
            .padding(.horizontal, DS.Space.gutterList)
        }
    }

    @ViewBuilder
    private func loaded(_ month: ExpenseMonth) -> some View {
        MonthNav(month: month, go: { target in Task { await model.goToMonth(target) } })
        TotalsCard(month: month)
        if let sentence = month.generalSentence {
            GeneralNote(text: sentence, showsLink: month.showsReportsLink)
        }
        ChipRow(month: month, selection: $chip)
        let rows = month.rows(for: chip)
        if rows.isEmpty {
            Text(month.emptyText)
                .font(.subheadline).foregroundStyle(Color.ds.muted)
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize * 2)
        } else {
            DSCardStack {
                ForEach(rows) { row in
                    if row.canEdit || !row.owedPayrollIds.isEmpty {
                        Button { edit(row) } label: { MonthRowView(row: row).contentShape(.rect) }
                            .buttonStyle(.plain)
                            .accessibilityHint(row.canEdit ? "Editar el gasto" : "Marcar la nómina como pagada")
                    } else {
                        MonthRowView(row: row)
                    }
                    if row.id != rows.last?.id { Divider().overlay(Color.ds.line) }
                }
            }
        }
    }
}

private struct MonthNav: View {
    let month: ExpenseMonth
    let go: (MonthYear) -> Void

    var body: some View {
        HStack {
            Button("Mes anterior", systemImage: "chevron.left") { go(month.previous) }
                .labelStyle(.iconOnly)
                .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize)
            Spacer()
            Text(month.title).font(.headline).foregroundStyle(Color.ds.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            // Next is disabled at the current month: nothing is booked in the future.
            Button("Mes siguiente", systemImage: "chevron.right") { go(month.next) }
                .labelStyle(.iconOnly)
                .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize)
                .disabled(!month.canGoNext)
        }
        .tint(Color.ds.ink)
    }
}

private struct TotalsCard: View {
    let month: ExpenseMonth

    var body: some View {
        DSCard {
            HStack(alignment: .top, spacing: DS.Space.s6) {
                figure(label: "Gastos de \(month.shortName) pagados", value: month.paidText, caption: month.paidCountText, tone: nil)
                figure(label: "Falta pagar del mes", value: month.owedText, caption: month.owedCountText, tone: .caution)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func figure(label: String, value: String, caption: String, tone: Tone?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Color.ds.muted)
            Text(value).font(.title3.monospaced().weight(.semibold))
                .foregroundStyle(tone?.color ?? Color.ds.ink)
                .minimumScaleFactor(0.7).lineLimit(1)
            Text(caption).font(.caption).foregroundStyle(Color.ds.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GeneralNote: View {
    let text: String
    let showsLink: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            Text(text).font(.footnote).foregroundStyle(Color.ds.ink2)
            if showsLink {
                // "Ver" opens today's Resultados until S27 (D5).
                NavigationLink("Ver", destination: ResultsView())
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: DS.minTapSize, alignment: .leading)
            }
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ds.line2.opacity(0.6), in: .rect(cornerRadius: DS.Radius.chip))
    }
}

private struct ChipRow: View {
    let month: ExpenseMonth
    @Binding var selection: ExpenseMonth.Chip

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Space.s2) {
                ForEach(month.chips, id: \.chip) { item in
                    let on = item.chip == selection
                    Button { selection = item.chip } label: {
                        Text("\(item.label) \(item.count)")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, DS.Space.s5)
                            .frame(minHeight: DS.minTapSize)
                            .background(on ? Color.ds.ink : Color.ds.line2, in: .capsule)
                            .foregroundStyle(on ? Color.ds.paper : Color.ds.ink2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .scrollClipDisabled()
    }
}

private struct MonthRowView: View {
    let row: ExpenseMonth.Row

    var body: some View {
        HStack(alignment: .top, spacing: DS.Space.s5) {
            BadgeIcon(text: row.icon, general: row.isGeneral)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(row.meta).font(.caption).foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: DS.Space.s3)
            VStack(alignment: .trailing, spacing: 2) {
                Text(row.amountText).font(.subheadline.monospaced().weight(.semibold)).foregroundStyle(Color.ds.ink)
                Label(row.statusText, systemImage: row.isPaid ? "checkmark.circle.fill" : "clock")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(row.isPaid ? Tone.positive.color : Tone.caution.color)
            }
            if row.canEdit || !row.owedPayrollIds.isEmpty {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold)).foregroundStyle(Color.ds.faint)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
        }
        .padding(DS.Space.s5)
        .frame(minHeight: DS.minTapSize)
        .accessibilityElement(children: .combine)
    }
}
