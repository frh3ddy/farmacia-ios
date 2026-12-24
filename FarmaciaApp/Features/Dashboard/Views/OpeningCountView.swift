import SwiftUI
import FarmaciaKit

// MARK: - Conteo general (Settings, owner)
//
// Starts and ends the store's Conteo general (tasks/opening-count-epic.md). While
// it's open, every count at the store is a Conteo general: it fixes the stock the
// migration loaded without counting as shrinkage.

struct OpeningCountView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var session: StockCountSession?
    @State private var loaded = false
    /// The store `session` belongs to: a switch clears it, so another store's count (and its Terminar) never shows.
    @State private var loadedLocationId: String?
    @State private var loadFailed = false
    @State private var isWorking = false
    @State private var confirmStart = false
    @State private var past: [StockCountSummary] = []
    @State private var error: String? {
        didSet { showsError = error != nil }
    }
    @State private var showsError = false

    /// The scanner in count mode is open over this screen.
    let isCounting: Bool
    let count: () -> Void

    var body: some View {
        AlertListScreen(title: "Conteo general",
                        intro: session == nil
                            ? "Cuenta toda la sucursal y corrige las existencias. Al terminar eliges si las diferencias cuentan en la utilidad."
                            : "Cada conteo en esta sucursal se guarda como Conteo general. Al terminar eliges si las diferencias cuentan en la utilidad.",
                        reload: load) {
            if let session {
                StackCard {
                    LabeledContent("Iniciado", value: session.startedAt.formatted(date: .abbreviated, time: .shortened))
                    CardRule()
                    LabeledContent("Productos contados", value: "\(session.countedProducts)")
                    CardRule()
                    NavigationLink { UncountedListView(sessionId: session.id) } label: { linkRow("Ver no contados") }
                    .buttonStyle(.plain)
                }
                NavigationLink { StockCountReportView(countId: session.id) } label: { linkRow("Ver resultado y terminar") }
                    .buttonStyle(.plain)
                    .padding(.horizontal, DS.Space.s5)
                    .dsCardBackground()
                    .padding(.top, DS.Space.s4)
            } else if loadFailed {
                AlertFailure()
            } else if !loaded {
                ProgressView().frame(maxWidth: .infinity).padding(DS.Space.s7)
            }
            if !past.isEmpty {
                SectionHeader("Conteos anteriores")
                VStack(spacing: 0) {
                    ForEach(past) { count in
                        if count.id != past.first?.id { CardRule() }
                        NavigationLink { StockCountReportView(countId: count.id) } label: {
                            linkRow(DisplayDate.day(count.endedAt ?? count.startedAt), detail: count.detail)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, DS.Space.s5)
                    }
                }
                .dsCardBackground()
            }
        }
        .safeAreaInset(edge: .bottom) {
            if session != nil {
                PrimaryActionBar(title: "Contar", doneTitle: "", isSubmitting: false, isDone: false, ink: true, action: count)
            } else if loaded {
                PrimaryActionBar(title: "Iniciar conteo general", doneTitle: "", isSubmitting: isWorking, isDone: false, ink: true) { confirmStart = true }
            }
        }
        .onChange(of: isCounting) { if !isCounting { Task { await load() } } }
        // Reloads each time this reappears, e.g. back from the list.
        .task(id: authManager.currentLocation?.id) { await load() }
        .alert("¿Iniciar conteo general?", isPresented: $confirmStart) {
            Button("Cancelar", role: .cancel) {}
            Button("Iniciar") { Task { await run(.stockCountStart) } }
        } message: {
            Text("Mientras esté abierto, los conteos en \(authManager.currentLocation?.name ?? "esta sucursal") corrigen existencias. Al terminar eliges si las diferencias cuentan en la utilidad.")
        }
        .alert("No se pudo completar", isPresented: $showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
    }

    private func linkRow(_ title: String, detail: String? = nil) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(title).foregroundStyle(Color.ds.ink)
                if let detail { Text(detail).font(.caption).monospacedDigit().foregroundStyle(Color.ds.muted) }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.ds.muted).accessibilityHidden(true)
        }
        .padding(.vertical, detail == nil ? 0 : DS.Space.s4)
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
    }

    private func load() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        if loadedLocationId != locationId {
            session = nil
            past = []
            loaded = false
        }
        loadFailed = false
        do {
            let response: APIResponse<StockCountSession> = try await APIClient.shared.request(
                endpoint: .stockCountActive,
                queryParams: ["locationId": locationId]
            )
            session = response.data
            loaded = true
            loadedLocationId = locationId
        } catch {
            // No alert: this reloads each time the screen appears. A first load that fails shows
            // Reintentar; a reload that fails keeps what's on screen for this store.
            guard !Task.isCancelled else { return }
            loadFailed = !loaded
        }
        // Extra: without them (or on a server from before them) the rest still works.
        let counts: APIResponse<[StockCountSummary]>? = try? await APIClient.shared.request(endpoint: .stockCountList, queryParams: ["locationId": locationId])
        if let rows = counts?.data, authManager.currentLocation?.id == locationId { past = StockCountSummary.past(rows) }
    }

    /// Writes name the store shown, so they never land on the login session's store if the two differ.
    private var locationBody: [String: String]? {
        authManager.currentLocation.map { ["locationId": $0.id] }
    }

    private func run(_ endpoint: APIEndpoint) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await APIClient.shared.requestVoid(endpoint: endpoint, body: locationBody)
            await load()
        } catch {
            self.error = (error as? NetworkError)?.errorDescription ?? "No se pudo completar"
        }
    }
}

// MARK: - No contados

/// Products still showing stock that the Conteo general hasn't counted, to set to 0.
struct UncountedListView: View {
    let sessionId: String

    @EnvironmentObject private var authManager: AuthManager
    @State private var rows: [UncountedProduct]?
    @State private var zeroing: Set<String> = []
    /// "Poniendo en 0… 150 de 1900" while a long run goes batch by batch.
    @State private var zeroProgress: String?
    @State private var confirmAll = false
    @State private var loadFailed = false
    @State private var error: String? {
        didSet { showsError = error != nil }
    }
    @State private var showsError = false

    /// Every row but those with stock in during the count.
    private var zeroAll: ZeroAll { ZeroAll(rows ?? []) }

    var body: some View {
        List {
            if let rows, rows.isEmpty {
                ContentUnavailableView(
                    "Todo contado",
                    systemImage: "checkmark.circle",
                    description: Text("No quedan productos con existencias sin contar.")
                )
            }
            ForEach(rows ?? []) { row in
                HStack {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(row.name)
                        Text("\(row.units) uds · \(ReportFormat.currency(row.value))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if let received = row.receivedNote() {
                            Label(received, systemImage: "shippingbox")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    Spacer()
                    if zeroing.contains(row.productId) {
                        ProgressView()
                    } else {
                        // The owner chose this product: zero it even if stock came in during the count.
                        Button("Poner en 0") { Task { await zero([row.productId], includeReceived: true) } }
                            .buttonStyle(.bordered)
                            .disabled(!zeroing.isEmpty)
                    }
                }
            }
        }
        .overlay {
            if rows == nil, loadFailed {
                ContentUnavailableView {
                    Label("No se pudo cargar", systemImage: "wifi.exclamationmark")
                } actions: {
                    Button("Reintentar") { Task { await load() } }
                }
            } else if rows == nil {
                ProgressView()
            } else if let zeroProgress {
                ProgressView(zeroProgress)
                    .padding()
                    .background(.regularMaterial, in: .rect(cornerRadius: DS.Radius.l))
            }
        }
        .navigationTitle("No contados")
        .toolbar {
            if let rows, !rows.isEmpty {
                Button("Poner todos en 0") { confirmAll = true }
                    .disabled(!zeroing.isEmpty || zeroAll.productIds.isEmpty)
            }
        }
        .confirmationDialog("¿Poner todos en 0?", isPresented: $confirmAll, titleVisibility: .visible) {
            Button("Poner todos en 0", role: .destructive) {
                Task { await zero(zeroAll.productIds) }
            }
        } message: {
            Text(zeroAll.message)
        }
        .alert("No contados", isPresented: $showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
        .task { await load() }
        .pullToRefresh { await load() }
    }

    private func load() async {
        guard let locationId = authManager.currentLocation?.id else { return }
        do {
            let response: APIResponse<[UncountedProduct]> = try await APIClient.shared.request(
                endpoint: .stockCountUncounted(id: sessionId),
                queryParams: ["locationId": locationId]
            )
            rows = response.data ?? []
            loadFailed = false
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
            self.error = (error as? NetworkError)?.errorDescription ?? "No se pudo cargar la lista"
        }
    }

    private func zero(_ productIds: [String], includeReceived: Bool = false) async {
        zeroing = Set(productIds)
        defer {
            zeroing = []
            zeroProgress = nil
        }
        var results: [StockCountZeroResult] = []
        var stoppedBy: String?
        for batch in ZeroBatch.split(productIds) {
            if productIds.count > ZeroBatch.size {
                zeroProgress = "Poniendo en 0… \(results.count) de \(productIds.count)"
            }
            do {
                let response: APIResponse<[StockCountZeroResult]> = try await APIClient.shared.request(
                    endpoint: .stockCountZero(id: sessionId),
                    body: StockCountZeroRequest(productIds: batch, locationId: authManager.currentLocation?.id,
                                                includeReceived: includeReceived)
                )
                results += response.data ?? []
            } catch {
                stoppedBy = (error as? NetworkError)?.errorDescription ?? "No se pudo poner en 0"
                break
            }
        }
        self.error = ZeroOutcome(results, stoppedBy: stoppedBy).message
        await load()
    }
}
