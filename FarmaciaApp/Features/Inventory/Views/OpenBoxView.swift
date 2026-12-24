import SwiftUI
import FarmaciaKit

// MARK: - Abrir caja (board `AbrirCaja`, owner and manager)

/// Pick a box, by hand or by scanning it; under them, what sales opened by themselves.
struct OpenBoxView: View {
    /// A box to go straight to, once (from its suelto's detail).
    @State var opens: String? = nil

    @EnvironmentObject private var authManager: AuthManager
    @State private var links: AlertLoad<[LooseLinkPair]> = .loading
    @State private var automatic: [AutomaticOpening] = []
    /// Boxes sent to open from this phone with no answer yet.
    @State private var pending: Set<String> = []
    /// The search's pick; it goes to `opening` or `unlinked`, and the field clears.
    @State private var found: Product?
    @State private var opening: LooseLinkPair?
    /// A box with no suelto at this store.
    @State private var unlinked: Product?
    @State private var isLinking = false
    /// The box just opened, until another one is.
    @State private var done: BoxOpened?
    /// The box's and the pieces' adjustments that Square didn't take.
    @State private var squareFailures: [String] = []
    @State private var isRetrying = false
    @State private var retryMessage: String?
    @FocusState private var focused: Bool?

    private var locationId: String { authManager.currentLocation?.id ?? "" }
    private var storeName: String { authManager.currentLocation?.name ?? "esta tienda" }

    private func ordered(_ pairs: [LooseLinkPair]) -> [LooseLinkPair] {
        let groups = Dictionary(grouping: pairs) { BoxOpening.order(boxes: $0.box.totalInventory ?? 0, isPending: pending.contains($0.box.id)) }
        return groups.keys.sorted().flatMap { groups[$0] ?? [] }
    }

    var body: some View {
        AlertListScreen(title: "Abrir caja", intro: "Las piezas quedan como sueltos en \(storeName).", reload: load) {
            if let done {
                ResultCard(title: done.title, detail: done.detail, tone: .positive) {
                    NavigationLink("Ver en Movimientos") { GlobalActivityHistoryView() }
                }
                .padding(.top, DS.Space.s4)
                if !squareFailures.isEmpty { StackCard { squareNotice } }
            }
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                ProductSearchPicker(selected: $found, placeholder: "Busca o escanea la caja", field: true, focus: $focused, scanLabel: "Escanear caja",
                                    subtitle: { LooseLinkForm.pickerSubtitle(sku: $0.sku, quantity: $0.quantity, linked: $0.looseProductId != nil) },
                                    action: { product in
                                        guard links.value != nil else { return nil }
                                        guard let pair = pair(product) else { return "Vincular" }
                                        if pending.contains(pair.box.id) { return "Revisar" }
                                        return (pair.box.totalInventory ?? 0) > 0 ? "Abrir" : nil
                                    })
            }
            .padding(.top, DS.Space.s4)
            // Until the links are here, a linked box would look unlinked.
            .disabled(links.value == nil)

            if let unlinked {
                VStack(alignment: .leading, spacing: DS.Space.s3) {
                    StatusLabel("\(unlinked.displayName) no tiene suelto en \(storeName).", tone: .caution)
                    Button("Vincular") { isLinking = true }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: DS.minTapSize)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DS.Space.s5)
                .dsCardBackground()
                .padding(.top, DS.Space.s4)
            }

            SectionHeader("Cajas con suelto")
            if let pairs = links.value {
                if pairs.isEmpty {
                    Text(LooseLinkForm.linkedEmptyText(store: storeName)).font(.caption).foregroundStyle(Color.ds.muted)
                } else {
                    let pairs = ordered(pairs)
                    LazyVStack(spacing: 0) {
                        ForEach(pairs) { pair in
                            if pair.id != pairs.first?.id { CardRule() }
                            row(pair, isPending: pending.contains(pair.box.id))
                        }
                    }
                    .dsCardBackground()
                }
            } else if links.hasFailed {
                AlertFailure()
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }

            if !automatic.isEmpty { automaticSection }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink("Vínculos") { SueltosView() }
            }
        }
        // Each time it shows: back from opening, linking or a write-off, the stock changed.
        .task(id: locationId) { await load() }
        .onChange(of: found) { _, product in
            guard let product else { return }
            found = nil
            focused = nil
            opening = pair(product)
            unlinked = opening == nil ? product : nil
        }
        .onChange(of: locationId) { (links, automatic, unlinked, pending, done, squareFailures) = (.loading, [], nil, [], nil, []) }
        // Back from a box: it may have been answered, or left without an answer.
        .onChange(of: opening) { readPending() }
        .sheet(isPresented: $isLinking) {
            LooseLinkSheet(box: unlinked, links: links.value ?? []) { _ in
                unlinked = nil
                Task { await load() }
            }
        }
        .navigationDestination(item: $opening) { pair in
            BoxOpeningView(pair: pair) { done, failures in
                // Settling or linking has no result: the last one stays.
                if let done { (self.done, squareFailures) = (done, failures) }
                Task { await load() }
            }
        }
        .alert("Square", isPresented: Binding(get: { retryMessage != nil }, set: { if !$0 { retryMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(retryMessage ?? "")
        }
    }

    private func pair(_ product: Product) -> LooseLinkPair? {
        links.value?.first { $0.box.id == product.id || $0.loose.id == product.id }
    }

    @ViewBuilder
    private var squareNotice: some View {
        StatusLabel("Square no se actualizó. La app ya cambió las cajas y los sueltos\(authManager.isOwner ? "." : ": avisa al dueño para que lo reintente.")", tone: .caution)
        if authManager.isOwner {
            Button("Reintentar") { Task { await retry() } }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: DS.minTapSize)
                .disabled(isRetrying)
        }
    }

    private func retry() async {
        isRetrying = true
        defer { isRetrying = false }
        for id in squareFailures {
            let result = await SquareSyncRetry.run(.retryAdjustmentSquareSync(adjustmentId: id))
            retryMessage = result.message
            if result.synced { squareFailures.removeAll { $0 == id } } else { return }
        }
    }

    private func row(_ pair: LooseLinkPair, isPending: Bool) -> some View {
        let boxes = pair.box.totalInventory ?? 0
        let isOn = boxes > 0 || isPending
        return Button { opening = pair } label: {
            HStack(spacing: DS.Space.s4) {
                ProductThumbnail(product: pair.box)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(pair.box.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Label(pair.loose.displayName, systemImage: "arrow.turn.down.right").font(.footnote).foregroundStyle(Color.ds.ink2)
                    Text(BoxOpening.rowText(boxes: boxes, pieces: pair.box.quantity)).font(.caption).monospacedDigit().foregroundStyle(Color.ds.muted)
                    if isPending { StatusLabel("Sin respuesta: ¿se abrió?", tone: .caution).font(.caption.weight(.semibold)) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isOn { Text(isPending ? "Revisar" : "Abrir").font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor) }
            }
            .padding(DS.Space.s5)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        .opacity(isOn ? 1 : 0.45)
    }

    @ViewBuilder
    private var automaticSection: some View {
        SectionHeader("Abiertas por ventas · 7 días")
        LazyVStack(spacing: 0) {
            ForEach(Array(automatic.enumerated()), id: \.offset) { index, item in
                if index > 0 { CardRule() }
                HStack(spacing: DS.Space.s4) {
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        Text(item.productName).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                        Text(item.text).font(.caption).foregroundStyle(Color.ds.muted)
                    }
                    Spacer(minLength: 0)
                    Text(item.figure)
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(item.isShort ? Tone.critical.color : Color.ds.ink)
                }
                .padding(DS.Space.s5)
                .accessibilityElement(children: .combine)
            }
        }
        .dsCardBackground()
        Text("Cuando se vende un suelto y no hay piezas, se abre una caja sola. En rojo: se vendió sin piezas registradas; cuenta el anaquel o abre una caja.")
            .font(.caption)
            .foregroundStyle(Color.ds.muted)
            .padding(.top, DS.Space.s3)
    }

    private func readPending() {
        pending = PendingBoxOpening.boxes(.standard, locationId: locationId, among: links.value?.map(\.box.id) ?? [])
    }

    private func load() async {
        let locationId = locationId
        let since = LocalDay.string(from: Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date())
        async let opened: AutomaticOpeningsResponse? = try? APIClient.shared.request(
            endpoint: .automaticOpenings, queryParams: ["locationId": locationId, "since": since])
        do {
            let answer: LooseLinkListResponse = try await APIClient.shared.request(endpoint: .listLooseLinks)
            guard locationId == self.locationId else { return }
            links = .loaded(answer.data)
            readPending()
            if let boxId = opens {
                opens = nil
                opening = answer.data.first { $0.id == boxId }
            }
        } catch {
            if locationId == self.locationId, links.value == nil { links = links.after(failure: error) }
        }
        // Extra information: if it can't load, the section just isn't there.
        if let rows = await opened?.data, locationId == self.locationId { automatic = rows }
    }
}

/// A card with its content stacked, under the one before.
struct StackCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.s5)
            .dsCardBackground()
            .padding(.top, DS.Space.s4)
    }
}

/// How many boxes to open, and what changes.
private struct BoxOpeningView: View {
    let pair: LooseLinkPair
    /// The result, and the adjustments Square didn't take; nil when there's nothing to show.
    let onOpened: (BoxOpened?, [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var authManager: AuthManager
    @State private var opening: BoxOpening?
    @State private var loadFailed = false
    @State private var isOpening = false
    @State private var isLinking = false
    @State private var errorMessage: String?

    private var storeName: String { authManager.currentLocation?.name ?? "esta tienda" }

    var body: some View {
        AlertListScreen(title: "Abrir caja", intro: "Las piezas quedan como sueltos en \(storeName).", reload: load) {
            StackCard {
                product("Caja", pair.box, BoxOpening.rowText(boxes: opening?.maximum ?? pair.box.totalInventory ?? 0, pieces: pair.box.quantity))
                CardRule()
                product("Se vuelve", pair.loose, "Hay \(pair.loose.totalInventory ?? 0) sueltas ahora")
            }
            if let opening {
                content(opening)
            } else if loadFailed {
                AlertFailure()
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(DS.Space.s7)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let opening, opening.canOpen {
                PrimaryActionBar(title: opening.title, doneTitle: "Abierta", isSubmitting: isOpening, isDone: false, ink: true) {
                    Task { await open() }
                }
            }
        }
        .task { await load() }
        .sheet(isPresented: $isLinking) {
            // The list has the new pieces: choose the box again from there.
            LooseLinkSheet(box: pair.box, links: [pair]) { _ in onOpened(nil, []); dismiss() }
        }
    }

    @ViewBuilder
    private func content(_ opening: BoxOpening) -> some View {
        if let errorMessage {
            StackCard { StatusLabel(errorMessage, tone: .critical) }
        }
        if let question = opening.questionText {
            StackCard {
                RowNote(text: question, tone: .critical)
                Group {
                    NavigationLink("Ver Movimientos") { GlobalActivityHistoryView() }
                    Button("Sí se abrió", action: settle)
                    Button(opening.maximum > 0 ? "No se abrió: intentar de nuevo" : "No se abrió") {
                        // With none left there's nothing to try again.
                        if opening.maximum > 0 { self.opening?.confirmNotOpened() } else { settle() }
                    }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: DS.minTapSize)
            }
        } else if opening.canOpen {
            StackCard {
                HStack {
                    Text("Cajas por abrir").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Spacer()
                    RowStepper(value: opening.count, range: 1...opening.maximum, caption: opening.count == 1 ? "caja" : "cajas", name: "Cajas por abrir") {
                        self.opening?.setCount($0)
                    }
                    .disabled(isOpening || opening.mayHaveOpened)
                }
                CardRule()
                change("Cajas", opening.boxChange)
                change("Sueltos", opening.looseChange)
                if let note = opening.note { RowNote(text: note.text, tone: note.tone) }
            }
            Text("Las piezas conservan el costo de la caja. ¿Las piezas por caja están mal? Cámbialas en Vínculos: aplica en todas las sucursales.")
                .font(.caption)
                .foregroundStyle(Color.ds.muted)
                .padding(.top, DS.Space.s4)
        } else if opening.isBlocked {
            StackCard {
                RowNote(text: opening.blockedText ?? "", tone: .critical)
                // Its detail has the lots and Registrar merma.
                NavigationLink("Registrar merma de \(BoxOpening.boxes(opening.expiredBoxes))") { ProductDetailView(product: pair.box) }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: DS.minTapSize)
            }
        } else if opening.maximum > 0 {
            StackCard {
                StatusLabel("Faltan las piezas por caja.", tone: .caution)
                Button("Agregarlas") { isLinking = true }.font(.subheadline.weight(.semibold)).frame(minHeight: DS.minTapSize)
            }
        }
    }

    private func product(_ cap: String, _ product: Product, _ facts: String) -> some View {
        HStack(spacing: DS.Space.s4) {
            ProductThumbnail(product: product)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                CapLabel(cap)
                Text(product.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(facts).font(.caption).monospacedDigit().foregroundStyle(Color.ds.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func change(_ title: String, _ value: String) -> some View {
        LabeledContent(title) { Text(value).font(.body.weight(.medium).monospacedDigit()).foregroundStyle(Color.ds.ink) }
            .font(.footnote)
            .foregroundStyle(Color.ds.muted)
    }

    // MARK: - Actions

    /// An opening on its way or without an answer stays as it is: its repeat must be the same.
    private var canReload: Bool { !isOpening && opening?.mayHaveOpened != true }

    private func load() async {
        guard let locationId = authManager.currentLocation?.id, canReload else { return }
        do {
            let answer: ValuationReportResponse = try await APIClient.shared.request(
                endpoint: .valuationReport, queryParams: ["locationId": locationId, "productId": pair.box.id])
            guard canReload else { return } // Abrir was tapped meanwhile
            let count = opening?.count ?? 1
            opening = BoxOpening(boxId: pair.box.id, pieces: pair.box.quantity ?? 0, looseNow: pair.loose.totalInventory ?? 0,
                                 lots: answer.data.byProduct.first?.batches ?? [],
                                 pending: PendingBoxOpening.load(.standard, locationId: locationId, boxId: pair.box.id))
            opening?.setCount(count)
            loadFailed = false
        } catch {
            if opening == nil, !NetworkError.isCancellation(error) { loadFailed = true }
        }
    }

    private func open() async {
        guard let opening, opening.canOpen, !isOpening, let locationId = authManager.currentLocation?.id else { return }
        // Before sending: leaving the screen or closing the app loses the answer, not this.
        let sentAt = Date()
        PendingBoxOpening(request: opening.request, sentAt: sentAt).save(to: .standard, locationId: locationId)
        isOpening = true
        defer { isOpening = false }
        errorMessage = nil
        do {
            let answer: APIResponse<BreakBulkResult> = try await APIClient.shared.request(endpoint: .breakBulk, body: opening.request)
            let failures = [answer.data?.boxAdjustment, answer.data?.looseAdjustment].compactMap { $0 }
                .filter { $0.squareSync?.isSuccess == false }.map(\.adjustment.id)
            PendingBoxOpening.clear(.standard, locationId: locationId, boxId: pair.box.id)
            let boxes = answer.data?.boxAdjustment.adjustment.quantity.map(abs) ?? opening.count
            onOpened(BoxOpened(boxes: boxes, pieces: answer.data?.looseUnitsCreated ?? boxes * (pair.box.quantity ?? 0), box: pair.box.displayName,
                               loose: pair.loose.displayName, looseTotal: answer.data?.looseAdjustment.inventoryImpact?.newTotal, store: storeName), failures)
            dismiss()
        } catch {
            if NetworkError.mayHaveCommitted(error) {
                self.opening?.markMayHaveOpened(sentAt: sentAt)
                return
            }
            if let text = BoxOpening.alreadyOpenedText(error) {
                PendingBoxOpening.clear(.standard, locationId: locationId, boxId: pair.box.id)
                onOpened(BoxOpened(title: text), [])
                dismiss()
                return
            }
            errorMessage = (error as? NetworkError)?.errorDescription ?? error.localizedDescription
            if opening.mayHaveOpened {
                // This try was refused, maybe because the first one did open.
                self.opening?.markMayHaveOpened(sentAt: sentAt)
            } else {
                PendingBoxOpening.clear(.standard, locationId: locationId, boxId: pair.box.id)
            }
        }
    }

    /// Someone checked and there's nothing left to send.
    private func settle() {
        guard let locationId = authManager.currentLocation?.id else { return }
        PendingBoxOpening.clear(.standard, locationId: locationId, boxId: pair.box.id)
        onOpened(nil, [])
        dismiss()
    }
}

/// POST /inventory/break-bulk: the box's leg and the pieces' leg.
private struct BreakBulkResult: Decodable {
    struct Leg: Decodable {
        struct Adjustment: Decodable {
            let id: String
            /// Negative on the box's leg: how many were opened.
            let quantity: Int?
        }
        let adjustment: Adjustment
        /// Missing when a repeat answers with the first opening.
        let squareSync: SquareSyncResult?
        let inventoryImpact: Impact?
    }
    struct Impact: Decodable { let newTotal: Int }

    let looseUnitsCreated: Int?
    let boxAdjustment: Leg
    let looseAdjustment: Leg
}
