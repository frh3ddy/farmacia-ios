import SwiftUI
import FarmaciaKit

// MARK: - Fusionar productos (S38 #21 slice 4, owner only)
//
// Board: farmacia-design boards/Editar.dc.html, the merge sheet. This product stays;
// the other is archived and everything of it moves here. The words come from
// `MergeSummary`; the preview is GET /products/:other/merge-preview?into=:this and the
// merge is POST /products/:other/merge { intoProductId: this }. No undo.

/// The product that gets merged away.
struct MergeTarget: Equatable {
    let id: String
    let name: String
}

struct MergeProductsSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// The product that stays (the one being edited).
    let kept: Product
    /// Set when it starts from the taken-code card; nil starts with the picker.
    let preset: MergeTarget?
    /// The merged product's id and the units that moved to this one.
    let onMerged: (_ mergedId: String, _ units: Int) -> Void

    @State private var target: MergeTarget?
    @State private var picked: Product?
    @State private var pickedThis = false
    /// The merge is in flight: the sheet can't be closed (it would strand the result).
    @State private var isMerging = false
    @FocusState private var focus: PickerField?

    private enum PickerField: Hashable { case search }

    init(kept: Product, preset: MergeTarget?, onMerged: @escaping (String, Int) -> Void) {
        self.kept = kept
        self.preset = preset
        self.onMerged = onMerged
        _target = State(initialValue: preset)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let target {
                    MergePreviewView(kept: kept, target: target, isMerging: $isMerging,
                                     onBack: preset == nil ? { self.target = nil } : nil,
                                     onMerged: { units in
                        onMerged(target.id, units)
                        dismiss()
                    })
                } else {
                    picker
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.ds.paper)
            .navigationTitle("Fusionar productos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .disabled(isMerging)
                }
            }
        }
        .interactiveDismissDisabled(isMerging)
        .presentationDetents([.large])
    }

    private var picker: some View {
        Form {
            Section {
                ProductSearchPicker(selected: $picked, placeholder: "Producto duplicado", field: PickerField.search,
                                    focus: $focus, scanLabel: "Escanear producto") { product in
                    product.sku.map { "SKU \($0)" } ?? "Sin SKU"
                }
                if pickedThis {
                    Text("Elige otro producto: este es el que se queda.")
                        .font(.footnote)
                        .foregroundStyle(Color.ds.out)
                }
            } header: {
                Text("¿Cuál es el duplicado?")
            } footer: {
                Text("Se queda «\(kept.displayName)». El producto que elijas se archiva y todo lo suyo pasa a este.")
            }
        }
        .onChange(of: picked) { _, product in
            guard let product else { return }
            if product.id == kept.id {
                pickedThis = true
                picked = nil
            } else {
                pickedThis = false
                target = MergeTarget(id: product.id, name: product.displayName)
            }
        }
    }
}

// MARK: - Preview and confirm

private struct MergePreviewView: View {
    @Environment(\.dismiss) private var dismiss

    let kept: Product
    let target: MergeTarget
    @Binding var isMerging: Bool
    /// "Elegir otro": back to the picker, when the duplicate was picked here.
    let onBack: (() -> Void)?
    let onMerged: (_ units: Int) -> Void

    @State private var preview: MergePreview?
    @State private var failure: MergeSummary.Failure?
    @State private var isLoading = true

    private var summary: MergeSummary? {
        preview.map { MergeSummary(preview: $0, mergedName: target.name, keptName: kept.displayName) }
    }

    var body: some View {
        List {
            if let summary {
                Section {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(summary.leavingCaption).font(.caption).foregroundStyle(.secondary)
                        Text(summary.leavingName).font(.headline)
                        Text("Se queda").font(.caption).foregroundStyle(.secondary)
                        Text(summary.keptName).font(.headline)
                    }
                }
                Section("Pasa a este producto") {
                    ForEach(Array(summary.lines.enumerated()), id: \.offset) { _, line in
                        LabeledContent(line.label, value: line.value)
                    }
                }
                Section {
                    Text(summary.foot).font(.footnote)
                    Text(MergeSummary.noUndo)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.ds.out)
                }
            } else if isLoading {
                ProgressView().frame(maxWidth: .infinity)
            }
            if let failure {
                Section {
                    StatusLabel(failure.message, tone: .critical)
                    if failure.canRetry {
                        Button("Reintentar") { Task { await retry() } }
                    }
                    if let onBack {
                        Button("Elegir otro producto", action: onBack)
                    }
                }
            }
            Section {
                Button("Fusionar", role: .destructive) { Task { await merge() } }
                    .frame(maxWidth: .infinity)
                    .disabled(preview == nil || isMerging)
            }
        }
        .disabled(isMerging)
        .task { await load() }
    }

    private func retry() async {
        failure = nil
        if preview == nil { await load() } else { await merge() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let response: MergePreviewResponse = try await APIClient.shared.request(
                endpoint: .mergePreview(id: target.id), queryParams: ["into": kept.id])
            preview = response.data
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            failure = MergeSummary.failure(for: error)
        }
    }

    private func merge() async {
        guard let preview, !isMerging else { return }
        isMerging = true
        failure = nil
        defer { isMerging = false }
        do {
            let _: MergeResultResponse = try await APIClient.shared.request(
                endpoint: .mergeProduct(id: target.id), body: MergeRequest(intoProductId: kept.id))
            onMerged(preview.lots.units)
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            if MergeSummary.isLostAnswer(error) {
                await settleLostAnswer(error, units: preview.lots.units)
            } else {
                failure = MergeSummary.failure(for: error)
            }
        }
    }

    /// The POST timed out or lost its connection: it may have committed. Ask the preview again before offering
    /// a retry (a second POST would only say the product is archived).
    private func settleLostAnswer(_ error: Error, units: Int) async {
        var recheck: Error?
        do {
            let _: MergePreviewResponse = try await APIClient.shared.request(
                endpoint: .mergePreview(id: target.id), queryParams: ["into": kept.id])
        } catch {
            recheck = error
        }
        switch MergeSummary.afterLostAnswer(preview: recheck) {
        case .merged: onMerged(units)
        case .notMerged: failure = MergeSummary.failure(for: error)
        case .unknown: failure = MergeSummary.unknownOutcome
        }
    }
}
