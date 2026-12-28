import SwiftUI
import Charts
import FarmaciaKit

/// Board ResultadosDetalle: what's behind a line of Resultados, for one store at a time.
struct ResultDetailView: View {
    struct Store: Identifiable, Hashable {
        let id: String
        let name: String
        let result: StoreResult

        static func == (a: Store, b: Store) -> Bool { a.id == b.id && a.result == b.result }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    let kind: StoreResult.Detail
    let stores: [Store]
    let range: ResultsRange
    /// "Mes pasado · Noviembre completo"
    let rangeText: String
    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = ResultDetailViewModel()
    @State private var storeId: String
    @State private var tab = 0
    @State private var lowestFirst = false

    init(kind: StoreResult.Detail, stores: [Store], storeId: String, range: ResultsRange, rangeText: String) {
        self.kind = kind
        self.stores = stores
        self.range = range
        self.rangeText = rangeText
        _storeId = State(initialValue: storeId)
    }

    private var title: String {
        switch kind {
        case .salesAndCost: "Ventas y costo"
        case .gross: "Ganancia en mercancía"
        case .merma: "Merma"
        case .expenses: "Gastos de la sucursal"
        }
    }

    private var intro: String {
        switch kind {
        case .salesAndCost: "Qué se vendió y cuánto costó la mercancía que salió."
        case .gross: "Lo que se vendió menos lo que costó, producto por producto."
        case .merma: "Lo que se perdió (vencido, dañado, faltantes) menos lo que apareció después."
        case .expenses: "Los gastos que le tocan a este periodo."
        }
    }

    private var store: Store? { stores.first { $0.id == storeId } }
    private var detail: ResultDetail? {
        store.flatMap { viewModel.storeId == $0.id ? viewModel.detail(kind, result: $0.result, lowestFirst: lowestFirst) : nil }
    }

    var body: some View {
        AlertListScreen(title: title, intro: intro, reload: load) {
            if let note = viewModel.refresh.note(time: { $0.formatted(date: .omitted, time: .shortened) }), detail != nil {
                StatusLabel(note, tone: .caution)
                    .font(.caption)
                    .padding(.top, DS.Space.s4)
            }
            if stores.count > 1 {
                Picker("Sucursal", selection: $storeId) {
                    ForEach(stores) { Text(PayrollEntry.shortStore($0.name)).tag($0.id) }
                }
                .pickerStyle(.segmented)
                .padding(.top, DS.Space.s5)
            }
            if let detail {
                content(detail)
            } else if viewModel.refresh.hasFailed {
                AlertFailure()
            } else {
                SkeletonCard(rows: 6, hasFigure: true)
                    .padding(.top, DS.Space.s5)
            }
        }
        .task(id: storeId) { await load() }
    }

    private func load() async {
        await viewModel.load(kind, range: range, storeId: storeId)
    }

    @ViewBuilder private func content(_ detail: ResultDetail) -> some View {
        totalCard(detail)
        if detail.tabs.count > 1 {
            Picker("Ver", selection: $tab) {
                ForEach(detail.tabs.indices, id: \.self) { Text(detail.tabs[$0].name).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.top, DS.Space.s5)
        }
        // A tab can go away on a reload (days, months).
        let shown = detail.tabs[min(tab, detail.tabs.count - 1)]
        if kind == .gross, shown.days.isEmpty {
            HStack(spacing: DS.Space.s3) {
                BoardChip(title: "Dejan más", isOn: !lowestFirst) { lowestFirst = false }
                BoardChip(title: "Menor margen", isOn: lowestFirst) { lowestFirst = true }
            }
            .padding(.top, DS.Space.s3)
        }
        if !shown.days.isEmpty { MarginDaysCard(days: shown.days) }
        if shown.rows.isEmpty {
            ContentUnavailableView(kind == .merma ? "Sin pérdidas" : kind == .expenses ? "Sin gastos" : "Sin ventas",
                                   systemImage: kind == .merma ? "checkmark.circle" : "tray",
                                   description: Text("No hay nada que mostrar en este periodo."))
        } else {
            list(shown.caption, rows: shown.rows, more: shown.more)
        }
        if !shown.recovered.isEmpty { list("Recuperado · resta a la merma", rows: shown.recovered, more: nil) }
        if shown.showsSum, let sum = detail.sum { ResultsFootnote(text: sum) }
        if kind == .merma {
            ResultsFootnote(text: "No son merma: traspasos y cajas abiertas (la mercancía sigue en el negocio), el Conteo general que solo corrige las cantidades, las devoluciones de clientes (esas restan en Ventas) y lo «Cubierto por una venta» (se vendió sin haberse recibido en la app).")
        }
        if isSessionStore {
            if kind == .expenses { link("Ver y registrar gastos en Gastos") { GastosView() } }
            if kind == .gross { link("Ver los de margen bajo en Alertas") { AlertProductsView.lowMargin } }
        }
    }

    /// Gastos, Alertas, Movimientos and a product show the session's store.
    private var isSessionStore: Bool { storeId == authManager.currentLocation?.id }

    /// Movimientos goes back 30 days, and only the owner and the manager open it.
    private var movementsPeriod: StoreMovements.Period? {
        guard isSessionStore, authManager.isManager else { return nil }
        return .reaching(range.days().start)
    }

    private func link(_ title: String, @ViewBuilder destination: () -> some View) -> some View {
        NavigationLink(destination: destination) { LinkRow(title: title) }
            .buttonStyle(.plain)
            .dsCardBackground()
            .padding(.top, DS.Space.s5)
    }

    private func totalCard(_ detail: ResultDetail) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            Text([stores.count > 1 ? nil : store?.name, rangeText].compactMap { $0 }.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
            Text(detail.total)
                .font(.title2)
                .fontWeight(.bold)
                .monospaced()
                .foregroundStyle(kind == .merma && (store?.result.merma ?? 0) > 0 ? Tone.critical.color : Color.ds.ink)
            Text(detail.totalNote)
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCardBackground()
        .padding(.top, DS.Space.s5)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func list(_ caption: String, rows: [ResultDetail.Row], more: ResultDetail.More?) -> some View {
        SectionHeader(caption)
            .padding(.top, DS.Space.s6)
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                if index > 0 { CardRule() }
                if let id = rows[index].productId, isSessionStore {
                    NavigationLink { AlertProductDestination(productId: id, name: rows[index].name) } label: {
                        ResultDetailRow(row: rows[index], kind: kind, opens: true)
                    }
                    .buttonStyle(.plain)
                } else if let movements = rows[index].movements, let period = movementsPeriod {
                    NavigationLink { GlobalActivityHistoryView(kind: movements, period: period) } label: {
                        ResultDetailRow(row: rows[index], kind: kind, opens: true)
                    }
                    .buttonStyle(.plain)
                } else {
                    ResultDetailRow(row: rows[index], kind: kind, opens: false)
                }
            }
            if let more {
                CardRule()
                HStack {
                    Text(more.name)
                    Spacer(minLength: DS.Space.s3)
                    Text(more.amount).monospaced()
                }
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
                .padding(DS.Space.s5)
                .accessibilityElement(children: .combine)
            }
        }
        .dsCardBackground()
    }
}

private struct ResultDetailRow: View {
    let row: ResultDetail.Row
    let kind: StoreResult.Detail
    let opens: Bool

    private var name: String { kind == .expenses ? ExpenseType(rawValue: row.name)?.displayName ?? row.name : row.name }
    private var barColor: Color {
        switch kind {
        case .salesAndCost: Color.ds.ink2
        case .gross: row.isLow ? Tone.critical.color : Tone.positive.color
        case .merma: Tone.critical.color
        case .expenses: Tone.caution.color
        }
    }

    var body: some View {
        HStack(spacing: DS.Space.s4) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name)
                        .foregroundStyle(Color.ds.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: DS.Space.s3)
                    Text(row.amount)
                        .fontWeight(.medium)
                        .monospaced()
                        .foregroundStyle(Color.ds.ink)
                }
                .font(.subheadline)
                if let bar = row.bar { ShareBar(share: bar, color: barColor) }
                if row.detail != nil || row.tag != nil {
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.detail ?? "")
                            .foregroundStyle(Color.ds.muted)
                        Spacer(minLength: DS.Space.s3)
                        if let tag = row.tag {
                            Text(tag)
                                .fontWeight(row.isLow ? .semibold : .regular)
                                .foregroundStyle(row.isLow ? Tone.critical.color : Color.ds.muted)
                        }
                    }
                    .font(.caption)
                }
            }
            if opens { AlertChevron() }
        }
        .padding(DS.Space.s5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The margin of each day with sales.
private struct MarginDaysCard: View {
    let days: [ResultDetail.Day]

    var body: some View {
        let lowest = days.map(\.margin).min() ?? 0, highest = days.map(\.margin).max() ?? 0
        // Bars from zero would all look the same; from a bit below the lowest, the days differ.
        let floor = (lowest - 5).rounded(.down)
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            Text("Margen de cada día · \(text(lowest)) a \(text(highest))")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(Color.ds.ink)
            Chart(days, id: \.date) { day in
                if let date = LocalDay.date(from: String(day.date.prefix(10))) {
                    BarMark(x: .value("Día", date, unit: .day), yStart: .value("Base", floor), yEnd: .value("Margen", day.margin))
                        .foregroundStyle(Color.ds.ink2)
                }
            }
            .chartYScale(domain: floor...max(highest, floor + 1))
            .frame(height: 120)
            .environment(\.locale, Locale(identifier: "es_MX"))
            .accessibilityLabel("Margen de cada día, de \(text(lowest)) a \(text(highest))")
            Text("Las barras empiezan en \(text(floor)) para que se vea la diferencia entre días. Los días sin ventas no salen.")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
        }
        .padding(DS.Space.s5)
        .dsCardBackground()
        .padding(.top, DS.Space.s5)
    }

    private func text(_ margin: Double) -> String { "\(margin.formatted(.number.precision(.fractionLength(0))))%" }
}
