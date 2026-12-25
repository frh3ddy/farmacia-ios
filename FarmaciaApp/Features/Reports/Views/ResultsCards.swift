import SwiftUI
import FarmaciaKit

/// "En pocas palabras".
struct ResultsReadingCard: View {
    let reads: [String]

    var body: some View {
        if !reads.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                Text("En pocas palabras")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(Tone.info.color)
                ForEach(reads, id: \.self) {
                    Text($0)
                        .font(.subheadline)
                        .foregroundStyle(Color.ds.ink)
                }
            }
            .padding(DS.Space.s5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tone.info.color.opacity(0.08), in: .rect(cornerRadius: DS.Radius.card))
            .padding(.top, DS.Space.s5)
        }
    }
}

/// One store, line by line, each with its bar over the sales.
struct ResultLinesCard: View {
    let lines: [StoreResult.Line]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(lines, id: \.kind) { line in
                if line.kind != lines.first?.kind { CardRule() }
                row(line)
            }
        }
        .dsCardBackground()
        .padding(.top, DS.Space.s5)
    }

    private func row(_ line: StoreResult.Line) -> some View {
        let isStrong = [.sales, .gross, .leaves].contains(line.kind)
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
                Text(line.name)
                    .fontWeight(isStrong ? .semibold : .regular)
                    .foregroundStyle(isStrong ? Color.ds.ink : Color.ds.ink2)
                Spacer(minLength: DS.Space.s3)
                Text(line.amount)
                    .fontWeight(isStrong ? .semibold : .regular)
                    .monospacedDigit()
                    .foregroundStyle(line.kind == .leaves ? line.tone.color : Color.ds.ink)
                if let percent = line.percent {
                    Text(percent)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Color.ds.muted)
                        .frame(minWidth: 34, alignment: .trailing)
                }
            }
            .font(.subheadline)
            if let bar = line.bar {
                Capsule()
                    .fill(Color.ds.line2)
                    .frame(height: 5)
                    .overlay(alignment: .leading) {
                        GeometryReader { space in
                            Capsule()
                                .fill(line.tone == .neutral ? Color.ds.ink2 : line.tone.color)
                                .frame(width: bar == 0 ? 0 : max(5, space.size.width * bar))
                        }
                    }
                    .accessibilityHidden(true)
            }
            if let note = line.note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(line.kind == .leaves ? line.tone.color.opacity(0.08) : .clear)
        .accessibilityElement(children: .combine)
    }
}

extension StoreResult.Line {
    /// An expense comes with its server type.
    var name: String {
        if case .expense(let type) = kind { return ExpenseType(rawValue: type)?.displayName ?? type }
        return label
    }
}

/// The stores side by side; one below the other with the largest text.
struct ResultsComparisonCard: View {
    let names: [String]
    let rows: [StoreResult.ComparisonRow]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            if typeSize.isAccessibilitySize {
                ForEach(rows, id: \.kind) { row in
                    if row.kind != rows.first?.kind { CardRule() }
                    stacked(row)
                }
            } else if names.count > 2 {
                ScrollView(.horizontal) { columns.frame(minWidth: 180 + CGFloat(names.count) * 92) }
            } else {
                columns
            }
        }
        .dsCardBackground()
        .padding(.top, DS.Space.s5)
    }

    private var columns: some View {
        Grid(alignment: .trailing, horizontalSpacing: DS.Space.s4, verticalSpacing: 0) {
            GridRow {
                Color.clear.frame(height: 1)
                ForEach(names, id: \.self) {
                    Text($0)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                }
            }
            .padding(.vertical, DS.Space.s4)
            .accessibilityHidden(true)
            ForEach(rows, id: \.kind) { row in
                CardRule().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    title(row).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(row.cells.indices, id: \.self) { cell(row.cells[$0], in: row) }
                }
                .padding(.vertical, DS.Space.s4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(row))
            }
        }
        .padding(.horizontal, DS.Space.s5)
    }

    private func stacked(_ row: StoreResult.ComparisonRow) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            title(row)
            ForEach(names.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 0) {
                    Text(names[index]).font(.caption).foregroundStyle(Color.ds.muted)
                    cell(row.cells[index], in: row)
                }
            }
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(row))
    }

    private func isStrong(_ row: StoreResult.ComparisonRow) -> Bool { [.sales, .gross, .leaves].contains(row.kind) }

    private func title(_ row: StoreResult.ComparisonRow) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(row.label)
                .font(.subheadline)
                .fontWeight(isStrong(row) ? .semibold : .regular)
                .foregroundStyle(isStrong(row) ? Color.ds.ink : Color.ds.ink2)
            Text(row.hint)
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
        }
    }

    private func cell(_ cell: StoreResult.Cell?, in row: StoreResult.ComparisonRow) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(cell?.amount ?? "—")
                .font(.subheadline)
                .fontWeight(isStrong(row) ? .semibold : .regular)
                .foregroundStyle(row.kind == .leaves ? (cell?.tone.color ?? Color.ds.muted) : Color.ds.ink)
            if let percent = cell?.percent {
                Text(percent)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }

    private func spoken(_ row: StoreResult.ComparisonRow) -> String {
        let cells = zip(names, row.cells).map { name, cell in
            "\(name): \([cell?.amount ?? "sin datos", cell?.percent].compactMap { $0 }.joined(separator: ", "))"
        }
        return ([row.label] + cells).joined(separator: ". ")
    }
}

/// "Todo el negocio": what the stores leave, less the expenses of no store.
struct BusinessCard: View {
    let netProfit: Decimal
    let general: Decimal

    var body: some View {
        SectionHeader("Todo el negocio")
            .padding(.top, DS.Space.s6)
        VStack(spacing: 0) {
            row("Lo que dejan las sucursales", StoreMonthResult.pesos(netProfit + general))
            CardRule()
            row("Gastos generales", StoreMonthResult.pesos(-general))
            CardRule()
            row("Ganancia del negocio", StoreMonthResult.pesos(netProfit), tone: netProfit > 0 ? .positive : netProfit < 0 ? .critical : .neutral)
        }
        .dsCardBackground()
        ResultsFootnote(text: "Gastos generales: los que no son de una sucursal, como el contador o el software. No se reparten: solo restan al total del negocio.")
    }

    private func row(_ label: String, _ amount: String, tone: Tone? = nil) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(tone == nil ? Color.ds.ink2 : Color.ds.ink)
            Spacer(minLength: DS.Space.s3)
            Text(amount)
                .monospacedDigit()
                .foregroundStyle(tone.map(\.color) ?? Color.ds.ink)
        }
        .font(.subheadline)
        .fontWeight(tone == nil ? .regular : .semibold)
        .padding(DS.Space.s5)
        .accessibilityElement(children: .combine)
    }
}

/// "Falta pagar": listed, never subtracted.
struct UnpaidCard: View {
    let heading: String
    let month: String
    let groups: [(name: String?, bills: PendingBills)]
    let retry: () -> Void

    var body: some View {
        SectionHeader("Falta pagar")
            .padding(.top, DS.Space.s6)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(heading)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.ds.ink)
                Text("Cuando se paguen, se restan de \(month).")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            .padding(DS.Space.s5)
            if groups.contains(where: { $0.bills.unpaid.isPayrollMissing }) {
                RetryNote(text: "La nómina no se pudo leer de Square: sus montos no están en el total.", retry: retry)
                    .padding([.horizontal, .bottom], DS.Space.s5)
            }
            ForEach(groups.indices, id: \.self) { index in
                if let name = groups[index].name {
                    CardRule()
                    Text(name)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.muted)
                        .padding(.horizontal, DS.Space.s5)
                        .padding(.top, DS.Space.s4)
                }
                let rows = groups[index].bills.rows()
                ForEach(rows.indices, id: \.self) { item in
                    if item > 0 || groups[index].name == nil { CardRule() }
                    bill(rows[item])
                }
            }
        }
        .dsCardBackground()
        ResultsFootnote(text: "No se restan en lo que deja: cada uno cuenta en el mes que cubre cuando se paga."
            + (groups.contains { $0.bills.hasEstimate } ? " ~ es estimado." : ""))
    }

    private func bill(_ row: PendingBills.Row) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name)
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.ink)
                Text(row.detail)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: DS.Space.s3)
            Text(row.amount)
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(row.hasAmount ? Color.ds.ink : Color.ds.muted)
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s4)
        .accessibilityElement(children: .combine)
    }
}

struct RetryNote: View {
    let text: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatusLabel(text, tone: .caution)
                .font(.caption)
            Button("Reintentar", action: retry)
                .font(.caption)
                .fontWeight(.semibold)
                .frame(minHeight: DS.minTapSize)
        }
        .padding(.top, DS.Space.s3)
    }
}

struct ResultsFootnote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Color.ds.muted)
            .padding(.horizontal, DS.Space.s1)
            .padding(.top, DS.Space.s4)
    }
}
