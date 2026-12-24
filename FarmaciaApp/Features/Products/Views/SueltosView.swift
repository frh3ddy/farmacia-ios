import SwiftUI
import FarmaciaKit

// MARK: - Sueltos vinculados (board `Sueltos`, owner and manager)

/// Which suelto comes out of each box at this store. Opens from Abrir caja.
struct SueltosView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var links: AlertLoad<[LooseLinkPair]> = .loading
    @State private var query = ""
    @State private var editing: Editing?
    @State private var toast: String?

    /// The sheet: a box's link, or a new one.
    private struct Editing: Identifiable {
        let pair: LooseLinkPair?
        var id: String { pair?.id ?? "" }
    }

    private var storeName: String { PayrollEntry.shortStore(authManager.currentLocation?.name ?? "esta tienda") }

    var body: some View {
        AlertListScreen(title: "Sueltos vinculados",
                        intro: "Qué suelto sale de cada caja. Cada sucursal vincula el suyo; las piezas por caja valen en todas.", reload: load) {
            HStack(spacing: DS.Space.s3) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.ds.muted).accessibilityHidden(true)
                TextField("Buscar caja o suelto", text: $query)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                if !query.isEmpty {
                    Button("Borrar", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Color.ds.muted)
                }
            }
            .frame(minHeight: DS.minTapSize)
            .padding(.horizontal, DS.Space.s5)
            .dsCardBackground()
            .padding(.top, DS.Space.s4)

            if let pairs = links.value {
                let shown = pairs.filter { LooseLinkForm.matches(query, names: [$0.box.displayName, $0.loose.displayName]) }
                AlertListHeader(title: "Vinculadas en \(storeName)", count: shown.count)
                if shown.isEmpty {
                    Text(pairs.isEmpty ? LooseLinkForm.linkedEmptyText(store: storeName)
                         : "Nada vinculado con «\(query)». Toca Vincular para agregarlo.")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { pair in
                            if pair.id != shown.first?.id { CardRule() }
                            row(pair)
                        }
                    }
                    .dsCardBackground()
                }
            } else if links.hasFailed {
                AlertFailure()
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(DS.Space.s7)
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // Words, not a Label: the bar would show only its icon.
                Button("Vincular") { editing = Editing(pair: nil) }
                    .disabled(links.value == nil)
            }
        }
        .task(id: authManager.currentLocation?.id) {
            links = .loading
            await load()
        }
        .sheet(item: $editing) { editing in
            LooseLinkSheet(box: editing.pair?.box, links: links.value ?? []) { text in
                toast = text
                Task { await load() }
            }
        }
        .overlay(alignment: .bottom) { ToastBanner(text: toast) { toast = nil } }
    }

    private func row(_ pair: LooseLinkPair) -> some View {
        Button { editing = Editing(pair: pair) } label: {
            HStack(spacing: DS.Space.s4) {
                ProductThumbnail(product: pair.box)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(pair.box.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Label(pair.loose.displayName, systemImage: "arrow.turn.down.right").font(.footnote).foregroundStyle(Color.ds.ink2)
                    Text(LooseLinkForm.rowText(quantity: pair.box.quantity, boxes: pair.box.totalInventory ?? 0, loose: pair.loose.totalInventory ?? 0))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Color.ds.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.ds.muted).accessibilityHidden(true)
            }
            .padding(DS.Space.s5)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Edita el vínculo")
    }

    private func load() async {
        let locationId = authManager.currentLocation?.id
        do {
            let answer: LooseLinkListResponse = try await APIClient.shared.request(endpoint: .listLooseLinks)
            if locationId == authManager.currentLocation?.id { links = .loaded(answer.data) }
        } catch {
            if locationId == authManager.currentLocation?.id, links.value == nil { links = links.after(failure: error) }
        }
    }
}

// MARK: - Vincular / Editar vínculo

/// Box, suelto and piezas por caja. A box that already has a suelto here is edited, however it was chosen.
struct LooseLinkSheet: View {
    let links: [LooseLinkPair]
    let onSaved: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var authManager: AuthManager
    @State private var box: Product?
    @State private var suelto: Product?
    @State private var quantityText = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var confirmUnlink = false
    @FocusState private var focused: SueltosField?
    /// Opened from a box: it can't be changed for another.
    private let isFixed: Bool

    init(box: Product?, links: [LooseLinkPair], onSaved: @escaping (String) -> Void) {
        self.links = links
        self.onSaved = onSaved
        isFixed = box != nil
        _box = State(initialValue: box)
        _suelto = State(initialValue: links.first { $0.box.id == box?.id }?.loose)
        _quantityText = State(initialValue: LooseLinkForm.prefill(boxQuantity: box?.quantity))
    }

    private var storeName: String { PayrollEntry.shortStore(authManager.currentLocation?.name ?? "esta tienda") }
    private var original: LooseLinkPair? { links.first { $0.box.id == box?.id } }
    private var edit: LooseLinkEdit {
        LooseLinkEdit(boxId: box?.id, boxQuantity: box?.quantity, sueltoId: suelto?.id, originalSueltoId: original?.loose.id,
                      quantityText: quantityText, links: Dictionary(links.map { ($0.box.id, $0.loose.id) }) { first, _ in first })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    if let errorMessage { StackCard { StatusLabel(errorMessage, tone: .critical) } }
                    StackCard {
                        CapLabel("1 · Caja")
                        if isFixed, let box {
                            HStack(spacing: DS.Space.s4) {
                                ProductThumbnail(product: box)
                                Text(box.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                            }
                        } else {
                            picker($box, "Busca o escanea la caja", field: .box, scan: "Escanear caja")
                        }
                    }
                    if box != nil {
                        StackCard {
                            CapLabel("2 · Suelto")
                            picker($suelto, "Busca o escanea el suelto", field: .suelto, scan: "Escanear suelto")
                            if edit.isLoop {
                                RowNote(text: "Este suelto se abre de vuelta en la caja: vincularlos haría un círculo. Elige otro.", tone: .critical)
                            }
                        }
                    }
                    if box != nil, suelto != nil {
                        StackCard {
                            CapLabel("3 · Piezas por caja")
                            Stepper {
                                TextField("0", text: $quantityText)
                                    .keyboardType(.numberPad)
                                    .font(.title3.weight(.semibold).monospacedDigit())
                                    .formField(.quantity, focus: $focused)
                                    .accessibilityLabel("Piezas por caja")
                            } onIncrement: {
                                quantityText = String((Int(quantityText) ?? 0) + 1)
                            } onDecrement: {
                                quantityText = String(max(1, (Int(quantityText) ?? 1) - 1))
                            }
                            if let note = edit.piecesNote { RowNote(text: note, tone: .caution) }
                        }
                    }
                    if original != nil {
                        Button("Desvincular", role: .destructive) { confirmUnlink = true }
                            .frame(minHeight: DS.minTapSize)
                            .padding(.top, DS.Space.s4)
                    }
                }
                .disabled(isSubmitting)
                .padding(.horizontal, DS.Space.s6)
                .padding(.bottom, DS.Space.s7)
            }
            .background(Color.ds.paper)
            .primaryActionBar(PrimaryActionBar(title: edit.title(store: storeName), doneTitle: "Guardado", isSubmitting: isSubmitting, isDone: false,
                                               isReady: edit.request != nil, ink: true) { Task { await save() } })
            .formKeyboard(focus: $focused, order: FocusOrder([.box, .suelto, .quantity]))
            .navigationTitle(original == nil ? "Vincular suelto" : "Editar vínculo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.disabled(isSubmitting) }
            }
            .onChange(of: box) {
                quantityText = LooseLinkForm.prefill(boxQuantity: box?.quantity)
                suelto = original?.loose
                errorMessage = nil
            }
            .confirmationDialog("¿Desvincular en \(storeName)?", isPresented: $confirmUnlink, titleVisibility: .visible) {
                Button("Desvincular", role: .destructive) { Task { await unlink() } }
            } message: {
                Text("Las ventas del suelto ya no abrirán esta caja, y no podrás abrirla a mano. Las otras sucursales conservan su propio vínculo.")
            }
        }
        .interactiveDismissDisabled(isSubmitting)
    }

    private func picker(_ selected: Binding<Product?>, _ placeholder: String, field: SueltosField, scan: String) -> some View {
        ProductSearchPicker(selected: selected, placeholder: placeholder, field: field, focus: $focused, scanLabel: scan) { product in
            LooseLinkForm.pickerSubtitle(sku: product.sku, quantity: product.quantity, linked: links.contains { $0.box.id == product.id })
        }
    }

    private func save() async {
        guard let request = edit.request, let box, let suelto else { return }
        await send(request, boxId: box.id, done: LooseLinkForm.linkedText(box: box.displayName, suelto: suelto.displayName, store: storeName))
    }

    private func unlink() async {
        guard let box else { return }
        await send(.unlink, boxId: box.id, done: LooseLinkForm.unlinkedText(box: box.displayName, store: storeName))
    }

    /// The server's message (e.g. "… no se vende en Oriente") is shown as is.
    private func send(_ request: LooseLinkRequest, boxId: String, done: String) async {
        guard !isSubmitting else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        errorMessage = nil
        do {
            try await APIClient.shared.requestVoid(endpoint: .setLooseLink(productId: boxId), body: request)
            onSaved(done)
            dismiss()
        } catch {
            errorMessage = (error as? NetworkError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private enum SueltosField: Hashable { case box, suelto, quantity }
