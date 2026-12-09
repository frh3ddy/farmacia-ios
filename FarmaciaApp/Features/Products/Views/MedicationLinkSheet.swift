import SwiftUI
import FarmaciaKit

// MARK: - Vincular a un medicamento (S38 #21 slice 7a, owner only)
//
// Plan: tasks/editar-info-slice6-epic.md "Slice 7". For a product with no MedicationDefinition: pick an existing
// definition (GET /products/medication-definitions?q=) or describe a new one, confirm, then POST
// /products/:id/medication. The rules (body, validation, suggestions, labels, error words) live in
// FarmaciaKit `MedicationLinkDraft` / `MedicationLink`. No board copy exists; the words are plain Spanish.

struct MedicationLinkSheet: View {
    @Environment(\.dismiss) private var dismiss

    let product: Product
    /// The link is in place (or already was): Editar closes and the detail re-fetches.
    let onLinked: () -> Void

    @State private var draft = MedicationLinkDraft()
    @State private var query = ""
    @State private var results: [MedicationDefinitionSummary] = []
    @State private var searched = false
    @State private var searchFailed = false
    @State private var forms = MedicationLabels.forms
    @State private var routes = MedicationLabels.routes
    @State private var ingredientsList: [ActiveIngredient] = []
    @State private var ingredientsFailed = false
    @State private var listsLoaded = false
    @State private var ingredientQuery = ""
    @State private var confirming = false
    @State private var isLinking = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Cómo", selection: $draft.mode) {
                        Text("Buscar uno").tag(MedicationLinkDraft.Mode.existing)
                        Text("Crear uno nuevo").tag(MedicationLinkDraft.Mode.new)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("El nombre y la categoría no cambian. Editar mostrará presentación, receta y controlado en lugar de Información del producto y Otros atributos; esos datos no se borran.")
                }

                if draft.mode == .existing {
                    searchSections
                } else {
                    newDefinitionSections
                }

                Section {
                    if let failure {
                        StatusLabel(failure, tone: .critical)
                    }
                    Button("Guardar") { confirming = true }
                        .frame(maxWidth: .infinity)
                        .disabled(draft.request == nil || isLinking)
                } footer: {
                    if draft.mode == .new, let problem = draft.problem {
                        Text(problem)
                    }
                }
            }
            .disabled(isLinking)
            .navigationTitle("Agregar información de medicamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .disabled(isLinking)
                }
                if isLinking {
                    ToolbarItem(placement: .confirmationAction) {
                        ProgressView().accessibilityLabel("Vinculando")
                    }
                }
            }
            .confirmationDialog("¿Guardar este medicamento?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Guardar") { Task { await link() } }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text(confirmation)
            }
            .task(id: query) { await search() }
            .task(id: draft.mode) { await loadLists() }
        }
        .interactiveDismissDisabled(isLinking)
        .presentationDetents([.large])
    }

    private var confirmation: String {
        let target = draft.mode == .existing
            ? "«\(draft.picked?.name ?? "")»"
            : "un medicamento nuevo (o uno igual que ya exista)"
        return "«\(product.displayName)» queda vinculado a \(target). El nombre no cambia; puedes usar el nombre generado en Editar. Puedes quitar el vínculo después."
    }

    // MARK: - Buscar uno

    @ViewBuilder
    private var searchSections: some View {
        Section {
            TextField("Nombre o principio activo", text: $query)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if searchFailed {
                StatusLabel("No se pudo buscar. Revisa la conexión.", tone: .caution)
            } else if searched && results.isEmpty {
                Text("Sin resultados. Prueba otro nombre o crea uno nuevo.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Medicamento")
        }
        if !results.isEmpty {
            Section {
                ForEach(results) { definition in
                    Button {
                        draft.picked = definition
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                Text(definition.name).foregroundStyle(.primary)
                                Text(definition.detail).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if draft.picked?.id == definition.id {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(draft.picked?.id == definition.id ? .isSelected : [])
                }
            }
        }
    }

    // MARK: - Crear uno nuevo

    @ViewBuilder
    private var newDefinitionSections: some View {
        Section("Medicamento nuevo") {
            TextField("Nombre · opcional (se arma solo)", text: $draft.name)
            Picker("Forma", selection: $draft.form) {
                Text("Elegir").tag("")
                ForEach(forms, id: \.self) { Text(MedicationLabels.form($0)).tag($0) }
            }
            Picker("Vía", selection: $draft.route) {
                Text("Elegir").tag("")
                ForEach(routes, id: \.self) { Text(MedicationLabels.route($0)).tag($0) }
            }
            LabeledContent("Concentración") {
                TextField("500 mg", text: $draft.strength)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
            }
        }

        Section {
            ForEach($draft.ingredients) { $row in
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    HStack(spacing: DS.Spacing.xs) {
                        Text(row.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        TextField("Cantidad", text: $row.amount)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 80)
                            .accessibilityLabel("Cantidad de \(row.name)")
                        TextField("mg", text: $row.unit)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .frame(maxWidth: 50)
                            .accessibilityLabel("Unidad de \(row.name)")
                        Button("Quitar \(row.name)", systemImage: "xmark") { draft.remove(id: row.id) }
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                    }
                    if let error = draft.error(for: row) {
                        Text(error).font(.caption).foregroundStyle(Color.ds.out)
                    }
                }
            }
            if draft.canAddIngredient {
                TextField("Agregar principio activo", text: $ingredientQuery)
                    .autocorrectionDisabled()
                    .onSubmit(addTyped)
                ForEach(draft.suggestions(ingredientsList, query: ingredientQuery)) { suggestion in
                    Button {
                        draft.add(suggestion)
                        ingredientQuery = ""
                    } label: {
                        Label(suggestion.name, systemImage: "plus")
                    }
                }
                let typed = ingredientQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                if !typed.isEmpty {
                    Button("Agregar «\(typed)»", action: addTyped)
                }
                if ingredientsFailed {
                    StatusLabel("No se pudo cargar la lista: escribe el nombre completo.", tone: .caution)
                }
            }
        } header: {
            Text("Principios activos")
        } footer: {
            Text("Cantidad y unidad son opcionales, por ejemplo 500 mg.")
        }
    }

    private func addTyped() {
        draft.add(name: ingredientQuery, matching: ingredientsList)
        ingredientQuery = ""
    }

    // MARK: - Actions

    /// Debounced by the task restarting on each keystroke.
    private func search() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            results = []
            searched = false
            searchFailed = false
            return
        }
        do {
            try await Task.sleep(for: .milliseconds(300))
            let response: MedicationDefinitionsResponse = try await APIClient.shared.request(
                endpoint: .medicationDefinitions, queryParams: ["q": term])
            guard !Task.isCancelled else { return }
            results = response.data
            if let picked = draft.picked, !response.data.contains(where: { $0.id == picked.id }) { draft.picked = nil }
            searched = true
            searchFailed = false
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            results = []
            draft.picked = nil
            searchFailed = true
        }
    }

    /// Forms, routes and the ingredient list, once, when "Crear uno nuevo" first shows. A failed options call keeps
    /// the documented lists; a failed ingredient list leaves typing.
    private func loadLists() async {
        guard draft.mode == .new, !listsLoaded else { return }
        async let options: MedicationOptionsResponse? = try? APIClient.shared.request(endpoint: .medicationOptions)
        do {
            let response: ActiveIngredientsResponse = try await APIClient.shared.request(endpoint: .activeIngredients)
            ingredientsList = response.activeIngredients
            listsLoaded = true
        } catch {
            // A cancelled load (switching tabs) leaves listsLoaded false so the next visit loads again.
            if !NetworkError.isCancellation(error) {
                ingredientsFailed = true
                listsLoaded = true
            }
        }
        if let options = await options, !options.data.forms.isEmpty, !options.data.routes.isEmpty {
            forms = options.data.forms
            routes = options.data.routes
        }
    }

    private func link() async {
        guard let request = draft.request, !isLinking else { return }
        isLinking = true
        failure = nil
        defer { isLinking = false }
        do {
            try await APIClient.shared.requestVoid(endpoint: .linkMedication(id: product.id), body: request)
            onLinked()
            dismiss()
        } catch {
            guard !NetworkError.isCancellation(error) else { return }
            if let message = MedicationLink.failure(linking: error) {
                failure = message
            } else {
                onLinked()
                dismiss()
            }
        }
    }
}
