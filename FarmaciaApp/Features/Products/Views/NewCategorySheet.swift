import SwiftUI
import FarmaciaKit

// MARK: - Nueva categoría / subcategoría

/// POST /products/categories `{ name, parentId? }`; the API's Spanish on 400/404/409
/// ("Ya existe esa categoría").
/// Shared by Editar and Nuevo producto; the server allows it to the owner only.
struct NewCategorySheet: View {
    @Environment(\.dismiss) private var dismiss

    let parent: ProductCategory?
    let onCreated: (ProductCategory) -> Void

    @State private var name = ""
    @State private var isSaving = false
    @State private var failure: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre", text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { Task { await save() } }
                    if let failure {
                        StatusLabel(failure, tone: .critical)
                    }
                } footer: {
                    if let parent { Text("Dentro de \(parent.name)") }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.ds.paper)
            .navigationTitle(parent == nil ? "Nueva categoría" : "Nueva subcategoría")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView().accessibilityLabel("Guardando")
                    } else {
                        Button("Agregar") { Task { await save() } }
                            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled(isSaving)
    }

    private func save() async {
        let request = CreateCategoryRequest(name: name, parentId: parent?.id)
        guard !isSaving, !request.name.isEmpty else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let response: CreateCategoryResponse = try await APIClient.shared.request(endpoint: .createCategory, body: request)
            onCreated(response.data.category)
            dismiss()
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            failure = ProductEditDraft.message(for: error)
        }
    }
}
