import SwiftUI
import FarmaciaKit

/// What a Conteo general found. While it's open, the owner ends it here and says whether the
/// differences go to the profit; after, they can change it.
struct StockCountReportView: View {
    let countId: String

    @EnvironmentObject private var authManager: AuthManager
    @State private var report: StockCountReport?
    @State private var loadFailed = false
    @State private var isChoosing = false

    var body: some View {
        AlertListScreen(title: "Resultado", intro: intro, reload: load) {
            if let report {
                totals(report)
                if !report.isOpen { choiceCard(report) }
                differences("Faltaron", report.missing, tone: .critical)
                differences("Sobraron", report.extra, tone: .positive)
                uncounted(report)
            } else if loadFailed {
                AlertFailure()
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(DS.Space.s7)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if report?.isOpen == true {
                PrimaryActionBar(title: "Terminar conteo", doneTitle: "", isSubmitting: false, isDone: false, ink: true) { isChoosing = true }
            }
        }
        .sheet(isPresented: $isChoosing) {
            if let report { StockCountChoiceSheet(report: report) { Task { await load() } } }
        }
        .task(id: countId) { await load() }
    }

    private var intro: String {
        guard let count = report?.count else { return authManager.currentLocation?.name ?? "" }
        let start = DisplayDate.day(count.startedAt)
        return count.endedAt.map { "Del \(start) al \(DisplayDate.day($0))" } ?? "Abierto desde el \(start). Las existencias ya están corregidas."
    }

    private func totals(_ report: StockCountReport) -> some View {
        StackCard {
            row("Productos contados", report.totals.countedProducts.formatted())
            CardRule()
            row("Faltaron", "\(report.totals.missingUnits.formatted()) uds · \(ReportFormat.currency(report.totals.missingCost))")
            CardRule()
            row("Sobraron", "\(report.totals.extraUnits.formatted()) uds · \(ReportFormat.currency(report.totals.extraCost))")
            if report.totals.zeroedProducts > 0 {
                CardRule()
                row("Contados en 0", report.totals.zeroedProducts.formatted())
            }
            ForEach(report.notes, id: \.self) { RowNote(text: $0, tone: .caution) }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        LabeledContent {
            Text(value).monospacedDigit().foregroundStyle(Color.ds.ink)
        } label: {
            Text(label).foregroundStyle(Color.ds.ink2)
        }
        .font(.subheadline)
        .frame(minHeight: DS.minTapSize)
    }

    private func choiceCard(_ report: StockCountReport) -> some View {
        Group {
            SectionHeader("Utilidad")
            StackCard {
                Text(report.choice == true ? "Contado en la utilidad" : "Solo se corrigieron las existencias")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(report.choice == true ? report.profitText() : "La utilidad no cambió.")
                    .font(.caption).monospacedDigit().foregroundStyle(Color.ds.muted)
                if report.count.canAffectProfit {
                    Button("Cambiar") { isChoosing = true }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: DS.minTapSize)
                }
            }
        }
    }

    @ViewBuilder
    private func differences(_ title: String, _ rows: [StockCountReport.Difference], tone: Tone) -> some View {
        if !rows.isEmpty {
            SectionHeader("\(title) · \(rows.count)")
            LazyVStack(spacing: 0) {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { CardRule() }
                    HStack(spacing: DS.Space.s4) {
                        Text(row.name).foregroundStyle(Color.ds.ink)
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: DS.Space.s1) {
                            Text(row.unitsText).fontWeight(.semibold).foregroundStyle(tone.color)
                            Text(row.costText).font(.caption).foregroundStyle(Color.ds.muted)
                        }
                        .monospacedDigit()
                    }
                    .font(.subheadline)
                    .padding(DS.Space.s5)
                    .accessibilityElement(children: .combine)
                }
            }
            .dsCardBackground()
        }
    }

    @ViewBuilder
    private func uncounted(_ report: StockCountReport) -> some View {
        if let text = report.uncountedText, let rows = report.uncounted {
            SectionHeader("No contados")
            StackCard {
                Text(text).font(.subheadline).monospacedDigit().foregroundStyle(Color.ds.ink)
                if !rows.isEmpty {
                    if report.isOpen {
                        NavigationLink("Ver no contados") { UncountedListView(sessionId: countId) }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: DS.minTapSize)
                    } else {
                        DisclosureGroup("Ver productos") {
                            LazyVStack(spacing: DS.Space.s4) {
                                ForEach(rows) { row in
                                    LabeledContent(row.name, value: "\(row.units) uds").monospacedDigit()
                                }
                            }
                            .padding(.top, DS.Space.s4)
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
    }

    private func load() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        do {
            let response: APIResponse<StockCountReport> = try await APIClient.shared.request(
                endpoint: .stockCountReport(id: countId), queryParams: ["locationId": locationId])
            report = response.data
            loadFailed = report == nil
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
        }
    }
}
