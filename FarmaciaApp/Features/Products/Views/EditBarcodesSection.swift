import SwiftUI
import FarmaciaKit

// MARK: - Editar producto · Códigos de barras (S38 #21 slice 3)
//
// Board: docs/design/boards/Editar.dc.html, "Códigos de barras" (a card on Editar's canvas). Rows from
// GET /products/:id/barcodes; every change waits for Guardar (EditProductView PUTs
// the whole set). Rules and words: `BarcodeEditDraft`, `TakenCode`. Agregar código
// checks the code with the scan's exact search (+ the owner's stock); Escanear is
// presented by EditProductView's one sheet.

struct EditBarcodesSection: View {
    @EnvironmentObject private var authManager: AuthManager

    let productId: String
    /// nil while loading, or when the codes couldn't load (`failed`).
    @Binding var draft: BarcodeEditDraft?
    let failed: Bool
    /// The add form: open, and what's typed or scanned.
    @Binding var isAdding: Bool
    @Binding var typed: String
    let onScan: () -> Void
    /// "Revisar fusión": the code is another product's.
    let onMerge: (TakenCode.Candidate) -> Void

    @State private var openCode: String?
    @State private var asNewPresentation = true
    @State private var check: Check = .idle

    private enum Check: Equatable {
        case idle, checking
        /// The checked code and what the check found.
        case done(String, TakenCode, TakenCode.Candidate?)
        case failed
    }

    /// The board's section: a cap header, one card of rows, the note under it.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader("Códigos de barras")
            VStack(alignment: .leading, spacing: 0) {
                if let draft {
                    ForEach(draft.rows) { row in
                        codeRow(row, actions: draft.actions(for: row))
                            .padding(.horizontal, DS.Space.s5)
                            .padding(.vertical, 10)
                        CardRule()
                    }
                    Group {
                        if isAdding {
                            addForm(draft)
                        } else {
                            Button {
                                typed = ""
                                openCode = nil
                                isAdding = true
                            } label: {
                                Label("Agregar código · nueva presentación", systemImage: "plus")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.ds.ink)
                                    .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, DS.Space.s5)
                    .padding(.vertical, 4)
                } else if failed {
                    StatusLabel("No se pudieron cargar los códigos", tone: .caution)
                        .padding(DS.Space.s5)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                }
            }
            .dsCardBackground()
            Text("Todos los códigos escanean este producto. Square recibe el principal.")
                .font(.caption)
                .foregroundStyle(Color.ds.faint)
                .padding(.horizontal, DS.Space.s1 + 1)
                .padding(.top, DS.Space.s2)
        }
    }

    // MARK: Rows

    private func codeRow(_ row: BarcodeEditDraft.Row, actions: BarcodeEditDraft.Actions) -> some View {
        let isOpen = openCode == row.code
        let retired = row.role == .retired
        return VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Button {
                openCode = isOpen ? nil : row.code
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        HStack(spacing: DS.Spacing.xs) {
                            Text(row.code)
                                .monospacedDigit()
                                .foregroundStyle(retired ? .secondary : .primary)
                            Text(BarcodeEditDraft.tag(row.role))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(BarcodeEditDraft.meta(row))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Oculta las acciones" : "Muestra las acciones")

            if isOpen {
                HStack(spacing: DS.Spacing.s) {
                    if actions.canMakeMain {
                        Button("Hacer principal") { change { $0.makeMain(row.code) } }
                    }
                    if actions.canRetire {
                        Button("Ya no llega") { change { $0.retire(row.code) } }
                    }
                    if actions.canRemove {
                        Button("Quitar", role: .destructive) { change { $0.remove(row.code) } }
                    }
                    if let note = actions.note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private func change(_ edit: (inout BarcodeEditDraft) -> Void) {
        guard var next = draft else { return }
        edit(&next)
        draft = next
        openCode = nil
    }

    // MARK: Add

    private func addForm(_ draft: BarcodeEditDraft) -> some View {
        let newCode = draft.newCode(typed)
        return VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("Nuevo código")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: DS.Spacing.s) {
                TextField("Escanear o escribir", text: $typed)
                    .keyboardType(.numberPad)
                    .monospacedDigit()
                    .textFieldStyle(.roundedBorder)
                Button("Escanear", systemImage: "barcode.viewfinder", action: onScan)
                    .buttonStyle(.borderedProminent)
            }
            switch newCode {
            case .incomplete:
                EmptyView()
            case .refused(let reason):
                StatusLabel(reason, tone: .critical)
            case .ready(let code):
                checkResult(draft, code: code)
            }
            HStack(spacing: DS.Spacing.s) {
                Button("Cancelar") {
                    isAdding = false
                    typed = ""
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                if case .ready(let code) = newCode, case .done(let checked, .free, _) = check, checked == code {
                    Button("Agregar código") {
                        change { $0.add(code, asNewPresentation: asNewPresentation) }
                        isAdding = false
                        typed = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                }
            }
            .controlSize(.large)
        }
        .padding(.vertical, DS.Spacing.xs)
        .task(id: newCode) { await lookUp(newCode) }
    }

    @ViewBuilder
    private func checkResult(_ draft: BarcodeEditDraft, code: String) -> some View {
        switch check {
        case .done(let checked, _, _) where checked != code:
            ProgressView()
                .accessibilityLabel("Revisando el código")
        case .idle, .checking:
            ProgressView()
                .accessibilityLabel("Revisando el código")
        case .failed:
            StatusLabel("No se pudo revisar el código. Revisa la conexión e intenta de nuevo.", tone: .caution)
        case .done(_, .free, _):
            Text(TakenCode.freeText)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let main = draft.mainCode {
                Toggle(isOn: $asNewPresentation) {
                    Text("Es la nueva presentación")
                    Text("Pasa a ser el principal; \(main) queda como «ya no llega» y sigue escaneando lo que queda en anaquel")
                }
            }
        case .done(_, .taken(let title, let detail), let owner):
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                StatusLabel(title, tone: .caution)
                Text(detail)
                    .font(.footnote)
                if let owner {
                    Text("Si es el mismo producto con nueva presentación, fusiónalos: todo pasa a este producto y el otro se archiva.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Revisar fusión") { onMerge(owner) }
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    /// The scan's exact search (every code form), then the owner's stock.
    private func lookUp(_ newCode: BarcodeEditDraft.NewCode) async {
        guard case .ready(let code) = newCode else {
            check = .idle
            return
        }
        guard let locationId = authManager.currentLocation?.id else {
            check = .failed
            return
        }
        check = .checking
        do {
            // Every form of the code: a first exact hit that is only this product must not hide another
            // product that has the 14-digit form.
            let answers = try await BarcodeLookup.exactResponses(of: code, isExact: { $0.exactMatch == true && !$0.data.isEmpty }) {
                let response: ProductListResponse = try await APIClient.shared.request(
                    endpoint: .listProducts,
                    queryParams: ["locationId": locationId, "search": $0, "exact": "true", "limit": "20"]
                )
                return response
            }
            let candidates = answers.flatMap(\.data).map { TakenCode.Candidate(id: $0.id, name: $0.displayName, createdAt: $0.createdAt) }
            let owner = TakenCode.owner(of: candidates, exactMatch: !answers.isEmpty, thisProductId: productId)
            var stock: [StoreStock] = []
            if let owner { stock = await APIClient.shared.storeStock(productId: owner.id) }
            guard !Task.isCancelled else { return }
            check = .done(code, TakenCode.make(owner: owner, stock: stock), owner)
        } catch {
            guard !Task.isCancelled, !NetworkError.isCancellation(error) else { return }
            check = .failed
        }
    }
}
