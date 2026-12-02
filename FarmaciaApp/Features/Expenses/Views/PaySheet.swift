import SwiftUI
import FarmaciaKit

// MARK: - Pay sheet (S21)
//
// FIXED, VARIES, bill period and payroll in one sheet, all driven by `PayDraft`.
// The button reads "Marcar pagado · $8,500.00" (or its disabled variants) and the
// request ids were made when the sheet opened, so tapping again after a timeout
// replays the same payment instead of booking a second one.

struct PaySheet: View {
    let model: GastosViewModel
    @FocusState private var amountFocused: Bool
    /// The bill's period is editable once the person asks to match the receipt.
    @State private var editingPeriod = false

    var body: some View {
        NavigationStack {
            if let draft = model.draft {
                form(draft)
                    .navigationTitle(draft.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { model.closePay() } }
                    }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(DS.Radius.sheet)
        .interactiveDismissDisabled(model.isPaying)
    }

    @ViewBuilder
    private func form(_ draft: PayDraft) -> some View {
        Form {
            Section {
                Text(draft.subtitle).font(.footnote).foregroundStyle(Color.ds.muted)
            }
            if draft.isPayroll {
                payroll(draft)
            } else {
                bill(draft)
            }
            if let error = model.payError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(Tone.critical.color)
                }
            }
            Section {
                Button("Recordarme mañana", systemImage: "bell") {
                    let id = draft.occurrenceId
                    model.closePay()
                    Task { await model.snooze(id) }
                }
                .foregroundStyle(Color.ds.muted)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { payBar(draft) }
    }

    // MARK: Bill

    @ViewBuilder
    private func bill(_ draft: PayDraft) -> some View {
        Section {
            if draft.editsAmount {
                LabeledContent("Monto") {
                    TextField("$0.00", text: Binding(
                        get: { model.draft?.amountInput ?? "" },
                        set: { model.draft?.amountInput = $0 }))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.body.monospaced())
                    .focused($amountFocused)
                }
                Text(draft.amountNote).font(.footnote).foregroundStyle(Color.ds.muted)
            } else {
                LabeledContent("Monto", value: draft.amountText).monospacedDigit()
            }
            LabeledContent("Corresponde a", value: draft.periodText)
            Text(draft.periodHint).font(.footnote).foregroundStyle(Color.ds.muted)
            DatePicker("Pagado el", selection: Binding(
                get: { model.draft.map { Self.date(from: $0.payDate) } ?? .now },
                set: { picked in model.draft?.setPayDate(StoreDay.today(now: picked)) }),
                in: ...Date.now, displayedComponents: .date)
            TextField("Referencia (opcional)", text: Binding(
                get: { model.draft?.reference ?? "" },
                set: { model.draft?.reference = $0 }))
        }
        if draft.isBill {
            Section("Periodo del recibo") {
                if editingPeriod {
                    DatePicker("Del", selection: periodBinding(start: true), displayedComponents: .date)
                    DatePicker("Al", selection: periodBinding(start: false), displayedComponents: .date)
                }
                Button(editingPeriod ? "Usar el de siempre" : draft.periodToggleLabel) {
                    if editingPeriod {
                        model.draft?.useDefaultPeriod()
                        editingPeriod = false
                    } else {
                        editingPeriod = true
                    }
                }
                .font(.footnote.weight(.semibold))
            }
        }
    }

    // MARK: Payroll

    @ViewBuilder
    private func payroll(_ draft: PayDraft) -> some View {
        Section {
            ForEach(draft.people) { person in
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Toggle(isOn: Binding(get: { person.isOn }, set: { _ in model.draft?.togglePerson(person.id) })) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(person.name).font(.subheadline.weight(.semibold))
                                Text(person.facts).font(.caption).foregroundStyle(Color.ds.muted)
                            }
                            Spacer()
                            Text(person.amountText).font(.subheadline.monospaced())
                        }
                    }
                    .toggleStyle(.switch)
                    if person.hasOther {
                        Toggle(isOn: Binding(get: { person.joined }, set: { _ in model.draft?.toggleJoin(person.id) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(person.otherTitle).font(.footnote)
                                Text(person.otherHint).font(.caption).foregroundStyle(Color.ds.muted)
                            }
                        }
                    }
                }
            }
        }
        Section {
            Text(draft.payrollNote).font(.footnote).foregroundStyle(Color.ds.muted)
            // S24: Nómina on the first person still checked and this week (Fredy 2026-12-02).
            NavigationLink("Revisar turnos") {
                NominaView(initialMemberId: draft.reviewTarget.memberId, initialWeek: draft.reviewTarget.week)
                    .environmentObject(AuthManager.shared)
            }.font(.footnote.weight(.semibold))
            DatePicker("Pagado el", selection: Binding(
                get: { model.draft.map { Self.date(from: $0.payDate) } ?? .now },
                set: { picked in model.draft?.setPayDate(StoreDay.today(now: picked)) }),
                in: ...Date.now, displayedComponents: .date)
            TextField("Referencia (opcional)", text: Binding(
                get: { model.draft?.reference ?? "" },
                set: { model.draft?.reference = $0 }))
        }
    }

    // MARK: Button

    private func payBar(_ draft: PayDraft) -> some View {
        VStack(spacing: DS.Spacing.s) {
            Button {
                amountFocused = false
                Task { _ = await model.pay() }
            } label: {
                Group {
                    if model.isPaying { ProgressView().tint(Color.ds.selInk).accessibilityLabel("Registrando el pago") }
                    else { Text(draft.payLabel).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center) }
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: DS.Radius.l))
            .controlSize(.large)
            .disabled(!draft.canPay)
            // While it is in flight, taps are ignored (the button keeps its look).
            .allowsHitTesting(!model.isPaying)
        }
        .padding(.horizontal, DS.Spacing.l)
        .padding(.vertical, DS.Spacing.s)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    // MARK: Dates

    private func periodBinding(start: Bool) -> Binding<Date> {
        Binding(
            get: {
                guard let d = model.draft else { return .now }
                return Self.date(from: start ? d.periodFrom : d.periodTo)
            },
            set: { picked in
                guard let d = model.draft else { return }
                let day = StoreDay.today(now: picked)
                model.draft?.setPeriod(from: start ? day : d.periodFrom, to: start ? d.periodTo : day)
            })
    }

    /// Noon on the store day, so any phone time zone shows the same calendar day.
    private static func date(from day: StoreDay) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) ?? .now
    }
}
