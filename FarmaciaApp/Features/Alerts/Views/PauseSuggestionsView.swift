import SwiftUI
import FarmaciaKit

/// Sugerencias para pausar (board `Sugerencias`, owner and manager). Nothing is paused without confirming it.
struct PauseSuggestionsView: View {
    private struct PauseForm: Identifiable {
        let product: Product
        let replacement: Product?
        var id: String { product.id }
    }

    @EnvironmentObject private var authManager: AuthManager
    @StateObject private var viewModel = PauseSuggestionsViewModel()
    @State private var form: PauseForm?
    @State private var isPausing = false
    @State private var isDismissing = false

    private var locationId: String { authManager.currentLocation?.id ?? "" }

    var body: some View {
        AlertListScreen(title: "Sugerencias", intro: intro, reload: { await viewModel.load(locationId: locationId) }) {
            if let page = viewModel.page.value {
                if page.items.isEmpty {
                    ContentUnavailableView("Nada por revisar", systemImage: "checkmark.circle",
                                           description: Text("Las sugerencias se calculan cada noche con las ventas y existencias de \(page.windowDays) días."))
                } else {
                    Text(page.totalLine)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.ds.ink)
                        .padding(.top, DS.Space.s4)
                    ForEach(page.sections) { section in
                        SectionHeader(section.title)
                        LazyVStack(spacing: 0) {
                            ForEach(section.items) { item in
                                if item.id != section.items.first?.id { Divider() }
                                row(item, windowDays: page.windowDays)
                            }
                        }
                        .dsCardBackground()
                    }
                    pager(page)
                }
            } else if viewModel.page.hasFailed {
                AlertFailure()
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(DS.Space.s7)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                ToastBanner(text: viewModel.toast) { viewModel.toast = nil }
                if let page = viewModel.page.value, !page.selectable.isEmpty { selectionBar(page) }
            }
            .animation(.default, value: viewModel.toast)
        }
        .task { await viewModel.load(locationId: locationId) }
        .task(id: viewModel.toast) {
            guard viewModel.toast != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { viewModel.toast = nil }
        }
        .sheet(item: $form) { form in
            PauseProductView(product: form.product, reason: .replacedByEquivalent, replacement: form.replacement) { _ in
                viewModel.toast = "Pausado: deja de alertar aquí"
                Task { await viewModel.load(locationId: locationId) }
            }
        }
        .alert("No se pudo completar", isPresented: Binding(get: { viewModel.errorMessage != nil }, set: { if !$0 { viewModel.errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var intro: String {
        "Productos que, según sus ventas y existencias, podrías dejar de vigilar aquí. Pausar solo quita sus alertas en esta sucursal y se reanuda solo cuando recibas mercancía. Nada se pausa sin que lo confirmes."
    }

    private func row(_ item: PauseSuggestion, windowDays: Int) -> some View {
        let isPicked = viewModel.picked.contains(item.id)
        return HStack(spacing: 0) {
            if item.kind != .equivalentSelling {
                Button {
                    if isPicked { viewModel.picked.remove(item.id) } else { viewModel.picked.insert(item.id) }
                } label: {
                    Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(isPicked ? Color.accentColor : Color.ds.faint)
                        .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.leading, DS.Space.s2)
                .accessibilityLabel("Seleccionar \(item.product.name)")
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
            NavigationLink { AlertProductDestination(productId: item.product.id, name: item.product.name) } label: {
                AlertItemRow(name: item.product.name, detail: item.reasonText(windowDays: windowDays))
            }
            .buttonStyle(.plain)
            if item.kind == .equivalentSelling {
                Button("Pausar…") {
                    Task {
                        if let (product, replacement) = await viewModel.products(for: item, locationId: locationId) {
                            form = PauseForm(product: product, replacement: replacement)
                        }
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .disabled(viewModel.isWorking)
                .padding(.trailing, DS.Space.s5)
            }
        }
    }

    @ViewBuilder
    private func pager(_ page: PauseSuggestionPage) -> some View {
        if page.totalPages > 1 {
            HStack {
                if page.page > 1 { Button("Anteriores") { go(page.page - 1) } }
                Spacer()
                if page.page < page.totalPages { Button("Ver los siguientes 50") { go(page.page + 1) } }
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: DS.minTapSize)
            .padding(.top, DS.Space.s5)
        }
    }

    private func go(_ number: Int) {
        viewModel.picked = []
        Task { await viewModel.load(page: number, locationId: locationId) }
    }

    private func selectionBar(_ page: PauseSuggestionPage) -> some View {
        let count = viewModel.selection.count
        let all = count == page.selectable.count
        return VStack(spacing: DS.Space.s4) {
            HStack {
                Text(count == 0 ? "Marca los que quieras pausar" : count == 1 ? "1 elegido" : "\(count) elegidos")
                    .foregroundStyle(Color.ds.muted)
                Spacer()
                Button(all ? "Quitar selección" : "Elegir los \(page.selectable.count) de esta página") {
                    viewModel.picked = all ? [] : Set(page.selectable.map(\.id))
                }
                .fontWeight(.semibold)
            }
            .font(.footnote)
            .monospacedDigit()
            HStack(spacing: DS.Space.s4) {
                Button { isDismissing = true } label: {
                    Text("Descartar").font(.headline).foregroundStyle(Color.ds.ink)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.card))
                }
                .confirmationDialog(count == 1 ? "¿Descartar esta sugerencia?" : "¿Descartar \(count) sugerencias?", isPresented: $isDismissing, titleVisibility: .visible) {
                    Button("Descartar") { Task { await viewModel.dismiss(viewModel.selection, locationId: locationId) } }
                } message: {
                    Text(count == 1 ? "Vuelve en \(page.windowDays) días, o antes si se vende o lo recibes." : "Vuelven en \(page.windowDays) días, o antes si se venden o los recibes.")
                }
                Button { isPausing = true } label: {
                    Text(count == 0 ? "Pausar" : "Pausar \(count)").font(.headline).monospacedDigit().foregroundStyle(Color.ds.card)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.card))
                }
                .confirmationDialog(count == 1 ? "¿Por qué lo pausas?" : "¿Por qué pausas estos \(count)?", isPresented: $isPausing, titleVisibility: .visible) {
                    ForEach(BulkPauseRequest.reasons, id: \.self) { reason in
                        Button(reason.label) { Task { await viewModel.pause(viewModel.selection, reason: reason, locationId: locationId) } }
                    }
                } message: {
                    Text("\(count == 1 ? "Deja" : "Dejan") de alertar en \(authManager.currentLocation?.name ?? "esta sucursal"). \(count == 1 ? "Se reanuda solo" : "Se reanudan solos") cuando recibas inventario.")
                }
            }
            .buttonStyle(.plain)
            .disabled(count == 0 || viewModel.isWorking)
            .opacity(count == 0 || viewModel.isWorking ? 0.4 : 1)
        }
        .padding(.horizontal, DS.Space.s6)
        .padding(.vertical, DS.Space.s4)
        .background(Color.ds.card)
    }
}
