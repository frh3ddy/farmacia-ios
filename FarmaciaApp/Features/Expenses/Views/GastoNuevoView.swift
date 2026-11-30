import SwiftUI
import FarmaciaKit

// MARK: - Nuevo gasto (S22)
//
// The GastoNuevo board (docs/design/boards/GastoNuevo.dc.html): amount first,
// type chips, whose it is, paid or owed, the month it counts in, details and
// "Se repite". Words and numbers come from FarmaciaKit through the view model.

struct GastoNuevoView: View {
    @State private var model: GastoNuevoViewModel
    @State private var showDetails = false
    private enum Field: Hashable { case amount, what, vendor, reference, notes }
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss
    private let network = NetworkMonitor.shared
    let onSaved: (String) -> Void

    init(role: StaffRole, storeId: String, storeName: String, onSaved: @escaping (String) -> Void) {
        _model = State(initialValue: GastoNuevoViewModel(role: role, storeId: storeId, storeName: storeName))
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                if !network.isConnected { offlineBanner }
                amountSection
                typeSection
                if model.isPayroll { payrollSection }
                if model.draft.type != nil {
                    whoseSection
                    if !model.isPayroll { paidSection }
                    monthSection
                    detailsSection
                    if model.isOwnerOrAccountant && !model.isPayroll { repeatSection }
                }
                if let error = model.saveError {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(Tone.critical.color)
                    }
                }
            }
            // Listo above the number pad (it has no return key) and ‹ › between fields.
            .formKeyboard(focus: $focusedField, order: focusOrder)
            // While typing, the keyboard bar (Listo) takes this spot; both would sit on the keyboard.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if focusedField == nil { bottomBar }
            }
            .navigationTitle("Nuevo gasto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                // Always reachable, keyboard up or down (the bottom bar hides while typing).
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save).disabled(!model.canSave)
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("Nuevo gasto").font(.headline)
                        Text("de \(model.storeName)").font(.caption).foregroundStyle(Color.ds.muted)
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(model.isSaving)
        .onAppear { focusedField = .amount }
        .task(id: network.isConnected) {
            model.draft.isOffline = !network.isConnected
            if network.isConnected, model.isPayroll { await model.loadPeople() }
        }
    }

    // MARK: Offline (D8)

    private var offlineBanner: some View {
        Section {
            Label("Sin conexión. Se guarda en este teléfono y se envía cuando vuelva la señal.", systemImage: "wifi.slash")
                .font(.footnote).foregroundStyle(Color.ds.muted)
        }
    }

    // MARK: Monto

    private var amountSection: some View {
        Section {
            TextField("$0.00", text: $model.draft.amountText)
                .keyboardType(.decimalPad)
                .font(.largeTitle.monospaced().weight(.semibold))
                .formField(Field.amount, focus: $focusedField)
                .accessibilityLabel("Monto")
            Text(amountHint).font(.footnote).foregroundStyle(Color.ds.muted)
            if let chip = model.draft.useLastChip, model.draft.amountText.isEmpty {
                Button(chip) { model.draft.useLast() }
                    .font(.footnote.weight(.semibold))
            }
        } header: { Text("Monto") }
    }

    private var amountHint: String {
        if model.isPayroll && model.draft.isOffline { return "Sin conexión no hay turnos de Square" }
        return model.draft.lastHint
    }

    // MARK: Tipo

    private var typeSection: some View {
        Section {
            FlowChips(chips: ExpenseDraft.chips, selected: model.draft.type) { model.pick($0) }
            Text("La mercancía de proveedores no se registra aquí: entra en Inventario › Recibir y su costo cuenta cuando se vende.")
                .font(.footnote).foregroundStyle(Color.ds.muted)
        } header: { Text("Tipo") }
    }

    // MARK: Nómina

    @ViewBuilder
    private var payrollSection: some View {
        Section {
            if model.draft.isOffline {
                Text("Horas de Square —").font(.subheadline.monospaced()).foregroundStyle(Color.ds.muted)
            } else if model.people.isEmpty, model.payrollError == nil {
                ProgressView().accessibilityLabel("Cargando al equipo")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DS.Space.s2) {
                        ForEach(model.people) { person in
                            ChipButton(label: person.givenName.isEmpty ? person.fullName : person.givenName,
                                       isOn: model.selectedPersonId == person.id) { model.selectPerson(person.id) }
                        }
                    }
                }
                Menu {
                    ForEach(model.weeks, id: \.lowerBound) { week in
                        Button(week.lowerBound.rangeText(to: week.upperBound)) { model.selectWeek(week) }
                    }
                } label: {
                    LabeledContent("Semana") {
                        HStack(spacing: DS.Space.s1) {
                            Text(model.draft.payrollWeek.map { $0.lowerBound.rangeText(to: $0.upperBound) } ?? "")
                            Image(systemName: "chevron.down").font(.caption)
                        }
                    }
                }
                if model.payrollLoading { ProgressView().accessibilityLabel("Leyendo turnos de Square") }
                if let entry = model.entry {
                    ForEach(entry.lines, id: \.text) { line in
                        Text(line.text).font(.subheadline.monospaced())
                    }
                    if entry.lines.count > 1 {
                        LabeledContent("Total de la semana", value: ExpenseFormat.money(entry.total)).monospacedDigit()
                    }
                }
            }
            if let note = model.payrollNote { Text(note).font(.footnote).foregroundStyle(Color.ds.muted) }
            if let error = model.payrollError {
                Text(error).font(.footnote).foregroundStyle(Tone.critical.color)
            }
        } header: { Text("Nómina de") }
    }

    // MARK: ¿De quién es el gasto?

    @ViewBuilder
    private var whoseSection: some View {
        Section {
            if model.isOwnerOrAccountant {
                Picker("¿De quién es el gasto?", selection: Binding(
                    get: { model.draft.isEffectivelyGeneral }, set: { model.setGeneral($0) })) {
                    Text("De \(model.storeName)").tag(false)
                    Text("General del negocio").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(model.isPayroll)
                Text(whoseHint).font(.footnote).foregroundStyle(Color.ds.muted)
            } else {
                Text("Es gasto de \(model.storeName): cuenta en lo que deja \(model.storeName). Los gastos generales del negocio los registra el dueño o el contador.")
                    .font(.footnote).foregroundStyle(Color.ds.muted)
            }
        } header: { Text("¿De quién es el gasto?") }
    }

    private var whoseHint: String {
        if model.isPayroll { return "La nómina siempre es de la sucursal donde se trabajó." }
        return model.draft.isEffectivelyGeneral
            ? "No cuenta en lo que deja una sucursal. Se ve en Reportes > Resultados."
            : "Cuenta en lo que deja \(model.storeName)."
    }

    // MARK: ¿Ya se pagó?

    @ViewBuilder
    private var paidSection: some View {
        Section {
            Picker("¿Ya se pagó?", selection: $model.draft.isPaid) {
                Text("Ya está pagado").tag(true)
                Text("Por pagar").tag(false)
            }
            .pickerStyle(.segmented)
            if model.draft.isPaid {
                DatePicker("Pagado el", selection: Binding(
                    get: { Self.date(model.draft.paidDate) },
                    set: { model.draft.setPaidDate(StoreDay.today(now: $0)) }),
                    in: ...Date.now, displayedComponents: .date)
            } else {
                DatePicker("Vence el", selection: Binding(
                    get: { Self.date(model.draft.dueDate) },
                    set: { model.draft.dueDate = StoreDay.today(now: $0) }),
                    displayedComponents: .date)
                ReminderMenu(title: "Recordarme", value: $model.remindOwed)
                Text("Aparece en el mes como Por pagar hasta que lo marques pagado.")
                    .font(.footnote).foregroundStyle(Color.ds.muted)
            }
        } header: { Text("¿Ya se pagó?") }
    }

    // MARK: Corresponde a (D5)

    private var monthSection: some View {
        Section {
            if model.draft.monthIsReadOnly {
                LabeledContent("Corresponde a", value: monthName(model.draft.countedMonth))
            } else {
                Picker("Corresponde a", selection: Binding(
                    get: { model.draft.countedMonth }, set: { model.draft.countsIn = $0 })) {
                    ForEach(model.draft.monthOptions, id: \.self) { Text(monthName($0)).tag($0) }
                }
            }
            Text(model.draft.monthHint).font(.footnote).foregroundStyle(Color.ds.muted)
        }
    }

    private func monthName(_ month: MonthYear) -> String {
        let name = MonthYear.monthNames[month.month - 1]
        return month.year == model.draft.today.year ? name : "\(name) \(month.year)"
    }

    // MARK: Detalles

    private var showsFolioAndNotes: Bool {
        showDetails || !model.draft.reference.isEmpty || !model.draft.notes.isEmpty
    }

    /// The text fields on screen, so ‹ › never step to a hidden one.
    private var focusOrder: FocusOrder<Field> {
        var fields: [Field] = [.amount]
        if model.draft.type != nil {
            fields += [.what, .vendor]
            if showsFolioAndNotes { fields.append(.reference) }
            if showsFolioAndNotes && !model.isPayroll { fields.append(.notes) }
        }
        return FocusOrder(fields)
    }

    @ViewBuilder
    private var detailsSection: some View {
        Section {
            TextField("Qué fue", text: $model.draft.what)
                .formField(Field.what, focus: $focusedField)
            TextField("A quién (opcional)", text: $model.draft.vendor)
                .formField(Field.vendor, focus: $focusedField)
            if showsFolioAndNotes {
                TextField("Folio o recibo", text: $model.draft.reference)
                    .formField(Field.reference, focus: $focusedField)
                if !model.isPayroll {
                    TextField("Notas", text: $model.draft.notes, axis: .vertical)
                        .formField(Field.notes, focus: $focusedField)
                }
            } else {
                Button("+ Folio y notas") { showDetails = true }.font(.footnote.weight(.semibold))
            }
        } header: { Text("Detalles") }
    }

    // MARK: Se repite (D6)

    @ViewBuilder
    private var repeatSection: some View {
        Section {
            Toggle("Se repite", isOn: $model.draft.repeats)
                .disabled(model.draft.isOffline)
            if model.draft.isOffline {
                Text("Sin conexión no se puede agregar a Recurrentes. Hazlo cuando vuelva la señal.")
                    .font(.footnote).foregroundStyle(Color.ds.muted)
            } else if model.draft.repeats {
                Text("Se agrega a Recurrentes: aparece en Por pagar y te avisa antes de vencer.")
                    .font(.footnote).foregroundStyle(Color.ds.muted)
                Picker("Frecuencia", selection: $model.draft.repeatFreq) {
                    Text("Semanal").tag(RecurringFrequency.weekly)
                    Text("Quincenal").tag(RecurringFrequency.biweekly)
                    Text("Mensual").tag(RecurringFrequency.monthly)
                    Text("Cada 2 meses").tag(RecurringFrequency.bimonthly)
                    Text("Anual").tag(RecurringFrequency.yearly)
                }
                ReminderMenu(title: "Aviso", value: $model.draft.remindDaysBefore)
                if let next = model.draft.nextText {
                    let aviso = model.draft.remindDaysBefore.map { $0 == 0 ? "aviso el mismo día" : "aviso \($0) \($0 == 1 ? "día" : "días") antes" } ?? "sin aviso"
                    Text("Próximo: \(next) · \(aviso)").font(.footnote).foregroundStyle(Color.ds.muted)
                }
            } else {
                Text("Para renta, servicios y otros pagos fijos.").font(.footnote).foregroundStyle(Color.ds.muted)
            }
        }
    }

    // MARK: Bottom bar

    /// The top bar's Guardar and the bottom bar's button share this.
    private func save() {
        focusedField = nil
        Task {
            if let toast = await model.save() {
                onSaved(toast)
                dismiss()
            }
        }
    }

    private var bottomBar: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            Text(model.summary)
                .font(.footnote)
                .foregroundStyle(model.canSave ? Color.ds.ink : Color.ds.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: save) {
                HStack {
                    if model.isSaving { ProgressView().tint(Color.ds.selInk) }
                    Text(model.isPayroll && model.draft.isOffline ? "Guardar" : model.draft.saveLabel)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!model.canSave)
        }
        .padding(DS.Space.s5)
        .background(.bar)
    }

    private static func date(_ day: StoreDay) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) ?? .now
    }
}

// MARK: - Pieces

private struct ChipButton: View {
    let label: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline.weight(isOn ? .semibold : .regular))
                .padding(.horizontal, DS.Space.s4)
                .padding(.vertical, DS.Space.s2)
                .foregroundStyle(isOn ? Color.ds.selInk : Color.ds.ink)
                .background(isOn ? Color.ds.sel : Color.ds.paper, in: .capsule)
                .overlay(Capsule().strokeBorder(Color.ds.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct FlowChips: View {
    let chips: [ExpenseDraft.Chip]
    let selected: ExpenseCategory?
    let pick: (ExpenseCategory) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            FlowLayout(spacing: DS.Space.s2) { buttons }
        }
    }

    @ViewBuilder private var buttons: some View {
        ForEach(chips, id: \.type) { chip in
            ChipButton(label: chip.label, isOn: selected == chip.type) { pick(chip.type) }
        }
    }
}

/// Wraps chips onto as many lines as they need.
private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0; var y: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].items.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + spacing))
            }
            var row = rows[rows.count - 1]
            row.width += (row.items.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.items.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

private struct ReminderMenu: View {
    let title: String
    @Binding var value: Int?

    var body: some View {
        Menu {
            ForEach(ReminderOption.all, id: \.self) { option in
                Button(ReminderOption.label(option)) { value = option }
            }
        } label: {
            LabeledContent(title) {
                HStack(spacing: DS.Space.s1) {
                    Text(ReminderOption.label(value))
                    Image(systemName: "chevron.down").font(.caption)
                }
            }
        }
    }
}
