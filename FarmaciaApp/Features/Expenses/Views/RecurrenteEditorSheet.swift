import SwiftUI
import FarmaciaKit

// MARK: - Nuevo / Editar recurrente (S23)
//
// The Recurrentes board's editor sheet (owner and accountant): name, type, whose,
// amount (or each person's pay for payroll, D7), schedule (D1, D2), period rule,
// reminder (D10), domiciliado, the push preview, pause (D4) and delete (D11).
// Every rule and word comes from `RecurringDraft` / `PayrollStaff`.

struct RecurrenteEditorSheet: View {
    @Bindable var model: RecurrenteEditorModel
    let storeName: String
    let onDone: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @FocusState private var focusedField: Field?
    private let network = NetworkMonitor.shared

    private enum Field: Hashable { case name, vendor, amount, salary(String) }

    private var draft: RecurringDraft { model.draft }

    var body: some View {
        NavigationStack {
            Form {
                if !network.isConnected {
                    Section {
                        Label("Sin conexión. Los recurrentes se cambian cuando vuelva la señal.", systemImage: "wifi.slash")
                            .font(.footnote).foregroundStyle(Color.ds.muted)
                    }
                }
                if let error = model.error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(Tone.critical.color)
                    }
                }
                whatSection
                whoseSection
                if draft.isPayroll { payrollSection } else { amountSection }
                scheduleSection
                if draft.isPayroll {
                    Section {
                        Text("Cada pago es del periodo que terminó el día antes del pago (semanal: de lunes a domingo) y cuenta en esos días.")
                            .font(.footnote).foregroundStyle(Color.ds.muted)
                    }
                } else {
                    periodSection
                }
                reminderSection
                if draft.hasPreview { previewSection }
                if !draft.isNew { manageSection }
            }
            .formKeyboard(focus: $focusedField, order: FocusOrder(focusOrder))
            .navigationTitle(draft.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save).disabled(!model.canSave)
                }
            }
            .confirmationDialog("¿Eliminar \(draft.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar", role: .destructive) { run { await model.delete() } }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Los gastos ya pagados se quedan en Gastos.")
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(model.isSaving)
        // Choosing Nómina in a blank rule loads the team too.
        .task(id: [network.isConnected, model.draft.isPayroll]) {
            model.draft.isOffline = !network.isConnected
            if network.isConnected { await model.loadStaff() }
        }
        .onChange(of: model.draft.schedule.freq) { _, freq in model.staff?.freq = freq }
    }

    private var focusOrder: [Field] {
        var fields: [Field] = [.name]
        if !draft.isPayroll { fields.append(.vendor) }
        if draft.kind == .fixed { fields.append(.amount) }
        if draft.isPayroll, let rows = model.staff?.rows { fields += rows.filter(\.isFixed).map { .salary($0.id) } }
        return fields
    }

    // MARK: Nombre, Tipo, A quién

    private var whatSection: some View {
        Section {
            TextField("Nombre", text: $model.draft.name, prompt: Text("Ej.: Renta del local"))
                .formField(Field.name, focus: $focusedField)
            Menu {
                ForEach(ExpenseDraft.chips, id: \.type) { chip in
                    Button(chip.label) { model.draft.setType(chip.type) }
                        .disabled(chip.type == .payroll ? !draft.canPickPayroll : draft.isPayroll && !draft.isNew)
                }
            } label: {
                LabeledContent("Tipo") {
                    HStack(spacing: DS.Space.s1) {
                        Text(draft.type.map(Self.typeLabel) ?? "Elige")
                            .foregroundStyle(draft.type == nil ? Color.ds.faint : Color.ds.ink2)
                        Image(systemName: "chevron.down").font(.caption)
                    }
                }
            }
            .disabled(draft.isPayroll && !draft.isNew)
            if let blocked = draft.payrollBlockedText {
                Text(blocked).font(.footnote).foregroundStyle(Color.ds.muted)
            }
            if !draft.isPayroll {
                TextField("A quién", text: $model.draft.vendor, prompt: Text("Opcional"))
                    .formField(Field.vendor, focus: $focusedField)
            }
        }
    }

    private static func typeLabel(_ type: ExpenseCategory) -> String {
        ExpenseDraft.chips.first { $0.type == type }?.label ?? type.title
    }

    // MARK: ¿De quién es?

    private var whoseSection: some View {
        Section {
            Picker("¿De quién es?", selection: $model.draft.isGeneral) {
                Text("De \(storeName)").tag(false)
                Text("General del negocio").tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(!draft.canGeneral)
            Text(draft.saveHint ?? draft.whoseHint).font(.footnote)
                .foregroundStyle(draft.saveHint == nil ? Color.ds.muted : Color.ds.out)
        } header: { Text("¿De quién es?") }
    }

    // MARK: Monto (D3)

    private var amountSection: some View {
        Section {
            Picker("Monto", selection: Binding(get: { draft.kind }, set: { model.draft.setKind($0) })) {
                Text("Siempre igual").tag(RecurringKind.fixed)
                Text("Varía").tag(RecurringKind.varies)
            }
            .pickerStyle(.segmented)
            if draft.kind == .fixed {
                TextField("Monto", text: $model.draft.amountText, prompt: Text("$0.00"))
                    .keyboardType(.decimalPad)
                    .font(.title3.monospaced().weight(.semibold))
                    .formField(Field.amount, focus: $focusedField)
                    .accessibilityLabel("Monto")
            } else {
                LabeledContent(draft.estimateLabel) {
                    Text(draft.estimateText).font(.body.monospaced()).foregroundStyle(Color.ds.ink2)
                }
            }
            Text(draft.amountHint).font(.footnote).foregroundStyle(Color.ds.muted)
        } header: { Text("Monto") }
    }

    // MARK: Nómina: Por persona (D7)

    @ViewBuilder
    private var payrollSection: some View {
        Section {
            Text("Esta es la nómina de \(storeName): por horas cuentan solo los turnos marcados aquí; el sueldo fijo se carga a la sucursal de la persona. Al pagar ves el monto de cada una.")
                .font(.footnote).foregroundStyle(Color.ds.muted)
            Text("Estos datos son de la persona y valen para la nómina de las dos sucursales.")
                .font(.footnote).foregroundStyle(Color.ds.muted)
            if let staff = model.staff {
                ForEach(staff.rows) { row in personRow(row, stores: staff.stores, per: draft.schedule.freq == .biweekly ? "por quincena" : "por semana") }
            } else if let error = model.staffError {
                RetryCard(message: error) { Task { await model.loadStaff() } }
            } else if network.isConnected {
                ProgressView().accessibilityLabel("Cargando al equipo")
            }
        } header: {
            HStack {
                Text("Por persona")
                Spacer()
                if let estimate = model.staff?.estimateText { Text(estimate).monospacedDigit().textCase(nil) }
            }
        } footer: {
            Text("Si das de alta a alguien en Square, entra por horas cuando tenga turnos. Apágala si no se le paga por nómina.")
        }
    }

    @ViewBuilder
    private func personRow(_ row: PayrollStaff.Row, stores: [PayrollStaff.Store], per: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            HStack(spacing: DS.Space.s4) {
                Text(row.initials)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(row.isOn ? Color.ds.card : Color.ds.muted)
                    .frame(width: 30, height: 30)
                    .background(row.isOn ? Color.ds.ink : Color.ds.line2, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name).font(.subheadline.weight(.semibold))
                    Text(row.facts).font(.caption).foregroundStyle(Color.ds.muted)
                }
                Spacer(minLength: DS.Space.s2)
                Text(row.amountText).font(.subheadline.monospaced())
                Toggle("Incluir a \(row.name)", isOn: Binding(
                    get: { row.isOn }, set: { model.staff?.setIncluded(row.id, $0) }))
                    .labelsHidden()
            }
            .opacity(row.isOn ? 1 : 0.5)
            if row.isOn {
                Picker("Pago de \(row.name)", selection: Binding(
                    get: { row.isFixed ? PayrollPerson.Mode.fixed : .hours },
                    set: { model.staff?.setMode(row.id, $0) })) {
                    Text("Por horas").tag(PayrollPerson.Mode.hours)
                    Text("Sueldo fijo").tag(PayrollPerson.Mode.fixed)
                }
                .pickerStyle(.segmented)
            }
            if row.isFixed {
                LabeledContent("Sueldo") {
                    HStack(spacing: DS.Space.s2) {
                        TextField("$0.00", text: Binding(
                            get: { row.fixedAmountText }, set: { model.staff?.setFixedAmount(row.id, $0) }))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.body.monospaced())
                            .formField(Field.salary(row.id), focus: $focusedField)
                        Text(per).font(.footnote).foregroundStyle(Color.ds.muted)
                    }
                }
                Picker("Se carga a", selection: Binding(
                    get: { row.homeLocationId ?? "" }, set: { model.staff?.setHome(row.id, $0) })) {
                    ForEach(stores, id: \.id) { Text($0.name).tag($0.id) }
                }
            }
        }
        .padding(.vertical, DS.Space.s1)
    }

    // MARK: Se repite (D1, D2)

    @ViewBuilder
    private var scheduleSection: some View {
        Section {
            if draft.isPayroll {
                // Payroll is always weekly (Monday to Sunday).
                LabeledContent("Frecuencia", value: RecurringDraft.frequencyOptions.first { $0.value == draft.schedule.freq }?.label ?? "Semanal")
            } else {
                FlowLayout(spacing: DS.Space.s2) {
                    ForEach(RecurringDraft.frequencyOptions, id: \.value) { option in
                        ChipButton(label: option.label, isOn: draft.schedule.freq == option.value) {
                            model.draft.setFrequency(option.value)
                        }
                    }
                }
            }
            switch draft.schedule.freq {
            case .weekly:
                Picker("Día de pago", selection: $model.draft.schedule.weekday) {
                    ForEach([1, 2, 3, 4, 5, 6, 0], id: \.self) { Text(StoreDay.weekdayNames[$0]).tag($0) }
                }
            case .biweekly:
                LabeledContent("Cada", value: "\(draft.schedule.firstPayment.weekdayText) · cada 2 semanas")
                DatePicker("Primer pago", selection: Binding(
                    get: { draft.schedule.firstPayment.noonDate }, set: { model.draft.schedule.firstPayment = StoreDay.today(now: $0) }),
                    in: draft.today.noonDate..., displayedComponents: .date)
            case .monthly:
                Picker("Día del mes", selection: $model.draft.schedule.dayOfMonth) {
                    ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                }
                if draft.schedule.showsShortMonthHint {
                    Text("En meses más cortos, el último día").font(.footnote).foregroundStyle(Color.ds.muted)
                }
            case .bimonthly, .yearly:
                DatePicker("Próximo pago", selection: Binding(
                    get: { draft.schedule.nextPayment.noonDate }, set: { model.draft.schedule.setNextPayment(StoreDay.today(now: $0)) }),
                    in: draft.today.noonDate..., displayedComponents: .date)
            case .unknown:
                EmptyView()
            }
            Text(draft.nextLine).font(.footnote).foregroundStyle(Color.ds.ink2)
            if let warning = draft.warning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(Tone.caution.color)
            }
        } header: { Text("Se repite") }
    }

    // MARK: Cada pago corresponde a

    private var periodSection: some View {
        Section {
            FlowLayout(spacing: DS.Space.s2) {
                ForEach(draft.periodOptions, id: \.value) { option in
                    ChipButton(label: option.label, isOn: draft.effectivePeriodRule == option.value) {
                        model.draft.periodRule = option.value
                    }
                }
            }
            Text(draft.periodHint).font(.footnote).foregroundStyle(Color.ds.muted)
            if let note = draft.periodChangeNote { Text(note).font(.footnote).foregroundStyle(Color.ds.muted) }
        } header: { Text("Cada pago corresponde a") }
    }

    // MARK: Recordatorio (D10), domiciliado

    @ViewBuilder
    private var reminderSection: some View {
        Section {
            FlowLayout(spacing: DS.Space.s2) {
                ForEach(RecurringDraft.reminderOptions, id: \.label) { option in
                    ChipButton(label: option.label, isOn: draft.remindDaysBefore == option.value) {
                        model.draft.remindDaysBefore = option.value
                    }
                }
            }
            LabeledContent("A las", value: "9:00 a.m.")
            if draft.kind == .fixed {
                Toggle("Se cobra solo (domiciliado)", isOn: $model.draft.autoPaid)
                Text(draft.autoHint).font(.footnote).foregroundStyle(Color.ds.muted)
            } else if draft.kind == .varies {
                Text("Si el banco lo cobra solo, igual te avisamos ese día: como el monto cambia, lo marcas pagado con el monto del recibo. El pago automático solo es para montos fijos.")
                    .font(.footnote).foregroundStyle(Color.ds.muted)
            }
        } header: { Text("Recordatorio") }
    }

    // MARK: Así te llega el aviso

    private var previewSection: some View {
        Section {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                HStack {
                    Text("Inventario").font(.caption.weight(.semibold)).foregroundStyle(Color.ds.muted)
                    Spacer()
                    Text(draft.pushWhen).font(.caption).foregroundStyle(Color.ds.muted)
                }
                Text(draft.pushTitle).font(.subheadline.weight(.semibold))
                Text(draft.pushBody(people: model.staff?.estimate.people, showsAmounts: PaymentReminderCenter.shared.showsAmounts)).font(.footnote).foregroundStyle(Color.ds.ink2)
            }
            .accessibilityElement(children: .combine)
        } header: { Text("Así te llega el aviso") }
    }

    // MARK: Pausar, Eliminar (D4, D11)

    private var manageSection: some View {
        Section {
            Button(draft.pauseLabel) { run { await model.togglePause() } }
                .disabled(!network.isConnected || model.isSaving)
            Text(draft.pauseLine).font(.footnote).foregroundStyle(Color.ds.muted)
            Button("Eliminar recurrente", role: .destructive) { confirmDelete = true }
                .disabled(!network.isConnected || model.isSaving)
            Text("Los gastos ya pagados se quedan en Gastos.").font(.footnote).foregroundStyle(Color.ds.muted)
        }
    }

    // MARK: Actions

    private func save() {
        focusedField = nil
        run { await model.save() }
    }

    /// Runs a save, pause or delete; a toast back means done: close and tell the list.
    private func run(_ action: @escaping () async -> String?) {
        Task {
            if let toast = await action() { onDone(toast) }
        }
    }
}

extension StoreDay {
    /// Noon in Mexico City on this day, for a DatePicker.
    var noonDate: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .now
    }
}
