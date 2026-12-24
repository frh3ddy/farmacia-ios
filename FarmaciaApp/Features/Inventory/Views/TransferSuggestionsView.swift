import SwiftUI
import FarmaciaKit

// MARK: - Para traspasar (board `ParaTraspasar`, owner and manager)

/// What this store can send another one. Nothing is sent from here: it goes to the saved list of Traspasar.
struct TransferSuggestionsView: View {
    let destination: Location
    /// Set by Traspasar, whose list is on screen: it adds them itself. Else they go to the saved list.
    var onAdd: ((TransferPicks) -> Void)?

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @State private var picks = TransferPicks()
    @State private var load: AlertLoad<String> = .loading // the store it loaded for
    @State private var added: String?
    @State private var errorMessage: String?

    private var store: String { PayrollEntry.shortStore(destination.name) }
    private var locationId: String { authManager.currentLocation?.id ?? "" }

    var body: some View {
        AlertListScreen(title: "Para traspasar", intro: intro, reload: refresh) {
            if load.value == locationId {
                if picks.rows.isEmpty {
                    ContentUnavailableView("Nada que enviar", systemImage: "checkmark.circle",
                                           description: Text("\(destination.name) tiene lo que necesita, o aquí no sobra."))
                } else {
                    if let warning = picks.warning(store: store) { warningCard(warning) }
                    AlertHeader(text: picks.countText)
                    VStack(spacing: 0) {
                        ForEach(picks.rows) { row in
                            if row.id != picks.rows.first?.id { CardRule() }
                            suggestion(row)
                        }
                    }
                    .dsCardBackground()
                }
                if let skipped = picks.skippedText(store: store) {
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        CapLabel("No se sugieren")
                        Text(skipped)
                            .font(.caption)
                            .foregroundStyle(Color.ds.muted)
                    }
                    .padding(.top, DS.Space.s6)
                }
            } else if load.hasFailed {
                AlertFailure()
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(DS.Space.s7)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if load.value == locationId, !picks.rows.isEmpty { bar }
        }
        .task(id: locationId) { await refresh() }
        .alert("No se agregaron", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var intro: String {
        "Lo que \(destination.name) necesita para sus días de venta y aquí sobra. Esta sucursal se queda con los suyos o con lo que normalmente tiene, lo que sea más. Las vencidas no cuentan."
    }

    private func warningCard(_ text: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text("Revisa caducidades antes de enviar")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                Text(text)
                    .font(.caption)
                    .foregroundStyle(Color.ds.ink2)
            }
        } icon: {
            Image(systemName: "timer").foregroundStyle(Tone.caution.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s5)
        .background(Tone.caution.color.opacity(0.09), in: .rect(cornerRadius: DS.Radius.card))
        .overlay { RoundedRectangle(cornerRadius: DS.Radius.card).strokeBorder(Tone.caution.color.opacity(0.4), lineWidth: DS.hairline) }
        .padding(.top, DS.Space.s5)
        .accessibilityElement(children: .combine)
    }

    private func suggestion(_ row: TransferSuggestion) -> some View {
        let quantity = picks.quantity(row), isOn = picks.isOn(row)
        return HStack(alignment: .top, spacing: 0) {
            Button { edit { $0.toggle(row) } } label: {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(isOn ? Color.accentColor : Color.ds.faint)
                    .frame(width: DS.minTapSize, height: DS.minTapSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .opacity(row.isBlocked ? 0 : 1)
            .disabled(row.isBlocked)
            .accessibilityHidden(row.isBlocked)
            .accessibilityLabel("Enviar \(row.product.name)")
            .accessibilityAddTraits(isOn ? .isSelected : [])
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                HStack(alignment: .top, spacing: DS.Space.s2) {
                    NavigationLink { AlertProductDestination(productId: row.product.id, name: row.product.name) } label: {
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            Text(row.product.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.ds.ink)
                            Text(row.facts(quantity: quantity, store: store))
                                .font(.caption)
                                .foregroundStyle(Color.ds.muted)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if !row.isBlocked {
                        RowStepper(value: quantity, range: 0...row.maxQuantity, caption: "enviar", name: row.product.name,
                                   color: isOn ? Color.ds.ink : Color.ds.faint) { value in edit { $0.setQuantity(value, of: row) } }
                    }
                }
                if let note = row.note(quantity: quantity, store: store) { RowNote(text: note.text, tone: note.tone) }
                if row.isBlocked {
                    // Its detail has the lots and Registrar merma.
                    NavigationLink("Registrar merma de \(row.expiredUnits) \(row.expiredUnits == 1 ? "ud" : "uds")") {
                        AlertProductDestination(productId: row.product.id, name: row.product.name)
                    }
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: DS.minTapSize)
                }
            }
            .padding(.vertical, DS.Space.s3)
        }
        .padding(.trailing, DS.Space.s4)
        .padding(.vertical, DS.Space.s2)
    }

    private var bar: some View {
        VStack(spacing: DS.Space.s4) {
            HStack {
                Text(added ?? "Para \(destination.name)")
                    .foregroundStyle(added == nil ? Color.ds.muted : Tone.positive.color)
                Spacer()
                if added == nil { Text(picks.totalText).fontWeight(.semibold).monospacedDigit() }
            }
            .font(.footnote)
            if added == nil {
                Button(action: add) { barLabel(picks.buttonTitle) }
                    .disabled(picks.picked.isEmpty)
                    .opacity(picks.picked.isEmpty ? 0.4 : 1)
            } else {
                NavigationLink { TransfersView() } label: { barLabel("Abrir el traspaso") }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DS.Space.s6)
        .padding(.vertical, DS.Space.s4)
        .background(Color.ds.card)
    }

    private func barLabel(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .monospacedDigit()
            .foregroundStyle(Color.ds.card)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.card))
    }

    // MARK: - Actions

    private func edit(_ change: (inout TransferPicks) -> Void) {
        change(&picks)
        added = nil
    }

    private func add() {
        if let onAdd {
            onAdd(picks)
            dismiss()
            return
        }
        guard let key = TransferDraftStore.key(employeeId: authManager.currentEmployee?.id, locationId: authManager.currentLocation?.id),
              TransferDraftStore.update(.standard, key: key, { picks.add(to: &$0) }) else {
            errorMessage = "No se pudo leer la lista guardada. Ábrela en Traspasar e intenta de nuevo."
            return
        }
        added = "\(picks.totalText) en el traspaso"
    }

    private func refresh() async {
        let locationId = locationId
        if load.value != locationId { (picks, added, load) = (TransferPicks(), nil, .loading) }
        do {
            let answer: TransferSuggestionsResponse = try await APIClient.shared.request(
                endpoint: .transferSuggestions, queryParams: ["fromLocationId": locationId, "toLocationId": destination.id])
            guard locationId == self.locationId else { return }
            picks.rows = answer.data.suggestions
            picks.skipped = answer.data.skipped
            load = .loaded(locationId)
        } catch {
            guard locationId == self.locationId, load.value == nil else { return } // what's on screen stays
            load = load.after(failure: error)
        }
    }

    private struct AlertHeader: View {
        let text: String
        var body: some View {
            CardHeader(title: "Sugeridos") {
                Text(text).font(.caption).monospacedDigit().foregroundStyle(Color.ds.muted)
            }
            .padding(.horizontal, DS.Space.s1 + 1)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s3)
        }
    }
}
