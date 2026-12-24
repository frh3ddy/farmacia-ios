import SwiftUI
import FarmaciaKit

// MARK: - Gastos recurrentes (S23)
//
// docs/design/boards/Recurrentes.dc.html: the store's rules ("Activos"), the
// business's own ("Generales del negocio", owner and accountant), and the editor
// sheet. Words and numbers come from FarmaciaKit through `RecurrentesViewModel`.

struct RecurrentesView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model = RecurrentesViewModel()
    private let network = NetworkMonitor.shared

    private var offline: Bool { !network.isConnected }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header
                content
            }
            .padding(.bottom, DS.Space.s7)
        }
        .background(Color.ds.paper)
        .navigationTitle("Gastos recurrentes")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if model.canEdit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Nuevo", systemImage: "plus") { model.startNew() }
                        .labelStyle(.titleAndIcon)
                        .disabled(offline)
                }
            }
        }
        .overlay(alignment: .bottom) { ToastBanner(text: model.toast, dismiss: model.dismissToast) }
        .animation(.default, value: model.toast)
        .sheet(item: $model.editor) { editor in
            RecurrenteEditorSheet(model: editor, storeName: model.storeName) { model.finished($0) }
        }
        .pullToRefresh { await model.reload() }
        .task(id: authManager.currentLocation?.id) {
            model.configure(role: authManager.currentEmployee?.role, store: authManager.currentLocation,
                            locations: authManager.availableLocations)
            await model.reload()
        }
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            Text("De \(model.storeName) · aparecen en Gastos › Por pagar y te avisan antes de vencer")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ds.ink2)
            if !model.canEdit {
                Text("Solo el dueño y el contador cambian los recurrentes. Tú los ves aquí y los pagas desde Gastos › Por pagar.")
                    .font(.footnote)
                    .foregroundStyle(Color.ds.muted)
            }
            if offline {
                Label("Sin conexión. Los recurrentes se cambian cuando vuelva la señal.", systemImage: "wifi.slash")
                    .font(.footnote)
                    .foregroundStyle(Color.ds.muted)
            }
        }
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s3)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch model.load {
        case .loading:
            ProgressView("Cargando los recurrentes")
                .frame(maxWidth: .infinity, minHeight: 120)
        case .failed(let message):
            RetryCard(message: message) { Task { await model.reload() } }
                .padding(.horizontal, DS.Space.gutterList)
                .padding(.top, DS.Space.s6)
        case .loaded(let list):
            if list.isEmpty {
                emptyState
            } else {
                if !list.active.rows.isEmpty { section("Activos", list.active) }
                if let general = list.general { section("Generales del negocio", general) }
                Text("Cada sucursal tiene sus propios recurrentes. Los avisos llegan a los teléfonos donde se activaron.")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.horizontal, DS.Space.gutterList + DS.Space.s1)
                    .padding(.top, DS.Space.s5)
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ section: RecurrentesList.Section) -> some View {
        HStack(alignment: .lastTextBaseline) {
            SectionHeader(title)
            if let monthly = section.monthlyText {
                Text(monthly)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.ds.muted)
                    .padding(.trailing, DS.Space.gutterList)
                    .padding(.bottom, DS.Space.s3)
            }
        }
        .padding(.leading, DS.Space.gutterList - DS.Space.s1)
        if !section.rows.isEmpty {
            DSCardStack {
                ForEach(section.rows) { row in
                    RecurrenteRowView(row: row) { model.edit(row.id) }
                    if row.id != section.rows.last?.id { Divider().overlay(Color.ds.line2) }
                }
            }
            .padding(.horizontal, DS.Space.gutterList)
        }
    }

    // MARK: Empty (D8, D9)

    @ViewBuilder
    private var emptyState: some View {
        DSCard {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                if model.canEdit {
                    Text("Empieza con lo que pagas cada mes").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Text("Toca uno y ajusta el monto y el día. Te avisamos antes de que venza y lo pagas desde Gastos con un toque.")
                        .font(.footnote).foregroundStyle(Color.ds.muted)
                    FlowLayout(spacing: DS.Space.s2) {
                        ForEach(RecurringDraft.Template.allCases, id: \.self) { template in
                            ChipButton(label: "+ \(template.label)", isOn: false) { model.startNew(template) }
                                .disabled(offline)
                        }
                    }
                } else {
                    Text("Todavía no hay gastos recurrentes en \(model.storeName).")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Text("Los da de alta el dueño o el contador.").font(.footnote).foregroundStyle(Color.ds.muted)
                }
            }
        }
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s6)
    }
}

// MARK: - Row

private struct RecurrenteRowView: View {
    let row: RecurrentesList.Row
    let open: () -> Void

    var body: some View {
        if row.isEditable {
            Button(action: open) { content(chevron: true) }
                .buttonStyle(.plain)
        } else {
            content(chevron: false)
        }
    }

    private func content(chevron: Bool) -> some View {
        HStack(spacing: DS.Space.s5) {
            Text(row.initials)
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.ds.ink2)
                .frame(width: 32, height: 32)
                .background(Color.ds.line2, in: .rect(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(row.rule).font(.footnote).foregroundStyle(Color.ds.ink2)
                Label(row.remind, systemImage: "bell")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            Spacer(minLength: DS.Space.s2)
            VStack(alignment: .trailing, spacing: 2) {
                Text(row.amountText).font(.subheadline.monospaced().weight(.semibold)).foregroundStyle(Color.ds.ink)
                if let next = row.nextText {
                    Text(next).font(.caption).foregroundStyle(Color.ds.muted)
                }
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ds.faint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s4)
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
