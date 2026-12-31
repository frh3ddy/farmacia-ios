import SwiftUI
import FarmaciaKit

// MARK: - Nómina (S24)
//
// ~/dev/farmacia-design/boards/Nomina.dc.html (canvas v292): who is clocked in now,
// a person's Square shifts for a week, month or range, what they cost and which store
// pays, and for owner and manager the "Ajustar turno" sheet. Words and numbers come
// from FarmaciaKit through `NominaViewModel`.

struct NominaView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var model = NominaViewModel()
    @State private var pickingRange = false
    /// "Revisar turnos" in Por pagar opens on this person and week; nil from Más.
    var initialMemberId: String?
    var initialWeek: ClosedRange<StoreDay>?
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
        .navigationTitle("Nómina")
        .navigationBarTitleDisplayMode(.large)
        .overlay(alignment: .bottom) { ToastBanner(text: model.toast, dismiss: model.dismissToast) }
        .animation(.default, value: model.toast)
        .sheet(isPresented: Binding(get: { model.edit != nil }, set: { if !$0 { model.closeSheet() } })) {
            ShiftSheet(model: model, offline: offline)
        }
        .pullToRefresh { await model.refresh() }
        .task(id: authManager.currentLocation?.id) {
            model.configure(role: authManager.currentEmployee?.role, employeeId: authManager.currentEmployee?.id,
                            sessionStartedAt: authManager.sessionStartedAt, store: authManager.currentLocation,
                            locations: authManager.availableLocations)
            model.start(memberId: initialMemberId, week: initialWeek)
            await model.loadTeam()
        }
        .onChange(of: network.isConnected) { _, connected in
            if connected { Task { await model.refresh() } }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            Text(model.scopeLine)
                .font(.footnote)
                .foregroundStyle(Color.ds.muted)
            if model.canPickScope {
                Picker("Sucursal", selection: Binding(get: { model.wantsAll }, set: { model.setScope(all: $0) })) {
                    Text(model.storeName).tag(false)
                    Text("Todas").tag(true)
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s2)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch model.teamState {
        case .loading:
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                // Square can take a few seconds: say what the wait is for.
                Text("Cargando los turnos de Square…").font(.caption).foregroundStyle(Color.ds.muted)
                SkeletonCard(rows: 3, hasFigure: true)
            }
            .padding(.horizontal, DS.Space.gutterList)
            .padding(.top, DS.Space.s3)
        case .offlineNoTeam:
            OfflineCard(text: "Los empleados y sus turnos vienen de Square y aún no se han cargado. Conéctate a internet y vuelve a intentar.") {
                Task { await model.refresh() }
            }
        case .failed(let message):
            LoadErrorCard(message: message) { Task { await model.refresh() } }
        case .loaded:
            if let stale = model.teamStaleAt ?? staleSummaryAt {
                staleBanner(stale)
            }
            chips
            live
            periodBar
            summary
        }
    }

    private var staleSummaryAt: Date? {
        if case .loaded(_, let savedAt, true) = model.summaryState { return savedAt }
        return nil
    }

    private func staleBanner(_ savedAt: Date) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s4) {
            Image(systemName: "wifi.slash").foregroundStyle(Color.ds.low)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text("Sin conexión · lo guardado").font(.footnote.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(NominaCache.staleText(savedAt: savedAt, now: Date())).font(.caption).foregroundStyle(Color.ds.ink2)
            }
            Spacer(minLength: 0)
            Button("Reintentar") { Task { await model.refresh() } }.font(.footnote.weight(.semibold))
        }
        .padding(DS.Space.s5)
        .dsCardBackground()
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s5)
    }

    // MARK: People (D1)

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Space.s2) {
                ForEach(model.team?.chips ?? []) { chip in
                    let on = chip.id == model.selectedId
                    Button { model.select(chip.id) } label: {
                        HStack(spacing: DS.Space.s3) {
                            Text(chip.initials)
                                .font(.caption2.weight(.bold))
                                .frame(width: 24, height: 24)
                                .background(on ? Color.ds.card : Color.ds.line2, in: .circle)
                                .foregroundStyle(on ? Color.ds.ink : Color.ds.ink2)
                                .overlay(alignment: .bottomTrailing) {
                                    if chip.isLive && !model.liveUnknown {
                                        Circle().fill(Color.ds.ok).frame(width: 9, height: 9)
                                            .offset(x: 2, y: 2)
                                    }
                                }
                            Text(chip.short).font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, DS.Space.s5)
                        .frame(minHeight: 36)
                        .background(on ? Color.ds.ink : Color.ds.card, in: .capsule)
                        .foregroundStyle(on ? Color.ds.card : Color.ds.ink2)
                        .overlay { if !on { Capsule().stroke(Color.ds.line, lineWidth: DS.hairline) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityLabel(chip.fullName + (chip.isLive ? ", en turno" : ""))
                }
            }
            .padding(.horizontal, DS.Space.gutterList)
        }
        .padding(.top, DS.Space.s5)
    }

    // MARK: En turno ahora (D9)

    @ViewBuilder
    private var live: some View {
        if model.liveUnknown && offline {
            Text("Sin conexión: no se sabe quién está en turno ahora.")
                .font(.caption).foregroundStyle(Color.ds.muted)
                .padding(.horizontal, DS.Space.gutterList + DS.Space.s1)
                .padding(.top, DS.Space.s3)
        } else if let team = model.team, !team.live.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: DS.Space.s3) {
                    Circle().fill(Color.ds.ok).frame(width: 7, height: 7)
                    Text("En turno ahora").font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(Color.ds.ok)
                    Spacer()
                    Text(team.asOf).font(.caption2.monospacedDigit()).foregroundStyle(Color.ds.faint)
                }
                .padding(.vertical, DS.Space.s3)
                ForEach(team.live) { row in
                    if row.id != team.live.first?.id { Divider().overlay(Color.ds.line2) }
                    Button { model.select(row.teamMemberId, thisWeek: true) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(row.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                                Text(row.detail).font(.caption.monospacedDigit()).foregroundStyle(Color.ds.muted)
                            }
                            Spacer()
                            Text(row.duration).font(.footnote.monospaced()).foregroundStyle(Color.ds.ok)
                        }
                        .frame(minHeight: DS.minTapSize)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(row.accessibilityLabel)
                }
            }
            .padding(.horizontal, DS.Space.s5)
            .padding(.bottom, DS.Space.s2)
            .dsCardBackground()
            .padding(.horizontal, DS.Space.gutterList)
            .padding(.top, DS.Space.s3)
        }
    }

    // MARK: Period (D3)

    private var periodBar: some View {
        let today = StoreDay.today()
        return VStack(spacing: DS.Space.s3) {
            Picker("Periodo", selection: Binding(get: { model.period.grain }, set: { grain in
                switch grain {
                case .week: model.setPeriod(.week(offset: 0))
                case .month: model.setPeriod(.month(offset: 0))
                case .range: pickingRange = true
                }
            })) {
                Text("Semana").tag(NominaPeriod.Grain.week)
                Text("Mes").tag(NominaPeriod.Grain.month)
                Text("Rango").tag(NominaPeriod.Grain.range)
            }
            .pickerStyle(.segmented)
            HStack {
                Button { model.setPeriod(model.period.previous) } label: {
                    Image(systemName: "chevron.left").frame(width: DS.minTapSize, height: DS.minTapSize)
                }
                .disabled(model.period.grain == .range)
                .accessibilityLabel("Periodo anterior")
                Spacer()
                Button { if model.period.grain == .range { pickingRange = true } } label: {
                    VStack(spacing: 1) {
                        Text(model.period.label(today: today)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                        Text(model.period.sub(today: today)).font(.caption).foregroundStyle(Color.ds.muted)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Button { model.setPeriod(model.period.next) } label: {
                    Image(systemName: "chevron.right").frame(width: DS.minTapSize, height: DS.minTapSize)
                }
                .disabled(!model.period.canGoNext)
                .accessibilityLabel("Periodo siguiente")
            }
            .foregroundStyle(Color.ds.ink)
        }
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s5)
        // Here, not next to the shift sheet on the ScrollView: sibling presentation modifiers can clash.
        .sheet(isPresented: $pickingRange) {
            RangeSheet(current: model.period) { model.setPeriod($0) }
        }
    }

    // MARK: Summary (D4, D5)

    @ViewBuilder
    private var summary: some View {
        switch model.summaryState {
        case .idle:
            EmptyView()
        case .loading:
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                // Square can take a few seconds: say what the wait is for.
                Text("Cargando los turnos de Square…").font(.caption).foregroundStyle(Color.ds.muted)
                SkeletonCard(rows: 3, hasFigure: true)
            }
            .padding(.horizontal, DS.Space.gutterList)
            .padding(.top, DS.Space.s3)
        case .offlineNothing(let saved):
            let who = model.selectedChip?.short ?? ""
            OfflineCard(text: "No hay nada guardado de \(who) para \(model.period.label(today: .today())). La nómina viene de Square: conéctate para verla.",
                        savedLabel: saved.map(NominaCache.savedLabel), goSaved: { if let saved { model.goToSaved(saved) } }) {
                model.loadSummary()
            }
        case .failed(let message):
            LoadErrorCard(message: message) { model.loadSummary() }
        case .loaded:
            if let s = model.summary(offline: offline) {
                // The card hides when the period has no shifts (Fredy 2026-12-01).
                if s.showsTotals { totals(s) }
                shifts(s)
            }
        }
    }

    private func totals(_ s: NominaSummary) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            Text(s.caption).font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(Color.ds.muted)
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
                Text(s.totalText).font(.system(.largeTitle, design: .monospaced).weight(.medium)).foregroundStyle(Color.ds.ink)
                if s.growing {
                    Text("y sigue sumando").font(.caption.weight(.semibold)).foregroundStyle(Color.ds.ok)
                }
            }
            Text(s.facts).font(.caption.monospacedDigit()).foregroundStyle(Color.ds.ink2)
            if !s.split.isEmpty {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text("Se carga a cada sucursal por sus horas").font(.caption2.weight(.semibold)).textCase(.uppercase)
                        .foregroundStyle(Color.ds.muted)
                    ForEach(s.split, id: \.name) { line in
                        HStack {
                            Text(line.name).foregroundStyle(Color.ds.ink2)
                            Spacer()
                            Text(line.amount).monospaced().fontWeight(.semibold)
                        }
                        .font(.caption)
                    }
                }
                .padding(DS.Space.s4)
                .background(Color.ds.line2, in: .rect(cornerRadius: 9))
            }
            ForEach([s.elsewhere, s.fixedNote, s.excludedNote, s.noRateNote].compactMap { $0 }, id: \.self) { note in
                Note(text: note, tint: note == s.noRateNote ? Color.ds.out : Color.ds.faint)
            }
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCardBackground()
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s3)
    }

    @ViewBuilder
    private func shifts(_ s: NominaSummary) -> some View {
        HStack(alignment: .lastTextBaseline) {
            SectionHeader("Turnos")
            Text(s.countText).font(.caption2.monospaced()).foregroundStyle(Color.ds.muted)
                .padding(.trailing, DS.Space.gutterList)
                .padding(.bottom, DS.Space.s3)
        }
        .padding(.leading, DS.Space.gutterList - DS.Space.s1)
        .padding(.top, DS.Space.s5)
        if s.rows.isEmpty {
            VStack(spacing: DS.Space.s3) {
                Text("Sin turnos en este periodo").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                Text(s.emptyText).font(.footnote).foregroundStyle(Color.ds.muted).multilineTextAlignment(.center)
            }
            .padding(DS.Space.s6)
            .frame(maxWidth: .infinity)
            .dsCardBackground()
            .padding(.horizontal, DS.Space.gutterList)
        } else {
            DSCardStack {
                ForEach(s.rows) { row in
                    ShiftRowView(row: row) { model.open(row, paysByHour: s.paysByHour) }
                    if row.id != s.rows.last?.id { Divider().overlay(Color.ds.line2) }
                }
            }
            .padding(.horizontal, DS.Space.gutterList)
            Text(s.footer)
                .font(.caption).foregroundStyle(Color.ds.muted)
                .padding(.horizontal, DS.Space.gutterList + DS.Space.s1)
                .padding(.top, DS.Space.s3)
        }
    }
}

// MARK: - Pieces

private struct Note: View {
    let text: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: DS.Space.s3) {
            Circle().fill(tint).frame(width: 6, height: 6).padding(.top, 5)
            Text(text).font(.caption).foregroundStyle(Color.ds.ink2)
        }
        .padding(DS.Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ds.line2, in: .rect(cornerRadius: 8))
    }
}

/// "error de Square": online, but Square (or the API) didn't answer.
private struct LoadErrorCard: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: DS.Space.s4) {
            Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(Color.ds.faint)
            Text("No se pudo cargar de Square").font(.headline).foregroundStyle(Color.ds.ink)
            Text(message).font(.footnote).foregroundStyle(Color.ds.muted).multilineTextAlignment(.center)
            Button("Reintentar", action: retry).inkProminent()
        }
        .padding(DS.Space.s7)
        .frame(maxWidth: .infinity)
        .dsCardBackground()
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s5)
    }
}

private struct OfflineCard: View {
    let text: String
    var savedLabel: String?
    var goSaved: () -> Void = {}
    let retry: () -> Void

    var body: some View {
        VStack(spacing: DS.Space.s4) {
            Image(systemName: "wifi.slash").font(.title2).foregroundStyle(Color.ds.faint)
            Text("Sin conexión").font(.headline).foregroundStyle(Color.ds.ink)
            Text(text).font(.footnote).foregroundStyle(Color.ds.muted).multilineTextAlignment(.center)
            Button("Reintentar", action: retry).inkProminent()
            if let savedLabel {
                Button(savedLabel, action: goSaved).font(.footnote.weight(.semibold))
            }
        }
        .padding(DS.Space.s7)
        .frame(maxWidth: .infinity)
        .dsCardBackground()
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.top, DS.Space.s5)
    }
}

private struct ShiftRowView: View {
    let row: NominaSummary.Row
    let open: () -> Void

    var body: some View {
        // Only editable rows are buttons (D6); the others are plain rows, not dimmed controls.
        if row.canEdit {
            Button(action: open) { content }
                .buttonStyle(.plain)
                .accessibilityLabel(row.accessibilityLabel)
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.accessibilityLabel)
        }
    }

    private var content: some View {
        HStack(spacing: DS.Space.s5) {
            VStack(spacing: 1) {
                Text(row.weekday).font(.caption2.weight(.semibold)).foregroundStyle(Color.ds.muted)
                Text(row.day).font(.title3.monospaced()).foregroundStyle(Color.ds.ink)
            }
            .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.range).font(.footnote.monospaced()).foregroundStyle(Color.ds.ink)
                Text(row.sub).font(.caption.weight(row.isOpen ? .semibold : .regular))
                    .foregroundStyle(row.isOpen ? Color.ds.ok : Color.ds.muted)
            }
            Spacer(minLength: DS.Space.s2)
            VStack(alignment: .trailing, spacing: 2) {
                Text(row.duration).font(.subheadline.monospaced()).foregroundStyle(Color.ds.ink)
                Text(row.cost).font(.caption.monospaced()).foregroundStyle(Color.ds.muted)
            }
            if row.canEdit {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Color.ds.faint)
            }
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, DS.Space.s4)
        .frame(minHeight: 58)
        .contentShape(.rect)
    }
}

// MARK: - Ajustar turno (D7, D8)

private struct ShiftSheet: View {
    @Bindable var model: NominaViewModel
    let offline: Bool

    var body: some View {
        NavigationStack {
            if let edit = model.edit {
                form(edit)
                    .navigationTitle("Ajustar turno")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancelar") { model.closeSheet() }.disabled(model.isSaving)
                        }
                    }
            }
        }
        .presentationDetents([.fraction(0.75), .large])
        .interactiveDismissDisabled(model.isSaving)
    }

    /// As the Nómina board (`estado: "ajustar turno"`).
    private func form(_ edit: ShiftEdit) -> some View {
        ScrollView {
            VStack(spacing: DS.Space.s5) {
                Text(edit.whoLine).font(.caption).foregroundStyle(Color.ds.muted)
                    .multilineTextAlignment(.center)
                times(edit)
                summary(edit)
                if let error = edit.error ?? model.sheetError {
                    note(error, color: Color.ds.out).fontWeight(.semibold)
                }
                if let text = edit.pastWeekNote(today: .today()) { note(text, color: Color.ds.ink2) }

                let isReady = edit.canSave && !offline
                Button {
                    Task { await model.save() }
                } label: {
                    Text(model.isSaving ? "Guardando…" : edit.saveLabel)
                        .font(.headline).foregroundStyle(isReady ? Color.ds.card : Color.ds.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(isReady ? Color.ds.ink : Color.ds.line, in: .rect(cornerRadius: DS.Radius.card))
                }
                .buttonStyle(.plain) // a disabled inkProminent hid "Sin cambios"
                .disabled(!isReady || model.isSaving)
                Text(offline ? "Sin conexión: los turnos no se pueden ajustar." : "El cambio se guarda en Square.")
                    .font(.caption).foregroundStyle(Color.ds.muted)

                delete(edit)
            }
            .padding(.horizontal, DS.Space.gutterList)
            .padding(.vertical, DS.Space.s3)
        }
        .background(Color.ds.paper)
    }

    private func times(_ edit: ShiftEdit) -> some View {
        VStack(spacing: 0) {
            DatePicker(selection: Binding(get: { edit.entrada }, set: { model.edit?.setEntrada($0) }),
                       displayedComponents: .hourAndMinute) { label("Entrada") }
                .timeRow()
            if edit.showsSwitch {
                CardRule()
                Toggle(isOn: Binding(get: { edit.hasSalida }, set: { model.edit?.setHasSalida($0) })) {
                    VStack(alignment: .leading, spacing: 1) {
                        label("Marcó salida")
                        Text(edit.salidaHint).font(.caption).foregroundStyle(Color.ds.muted)
                    }
                }
                .timeRow()
            }
            if let salida = edit.salida {
                CardRule()
                // The time, then "+1 día" when the salida is on a later day.
                HStack(spacing: DS.Space.s4) {
                    DatePicker(selection: Binding(get: { salida }, set: { model.edit?.setSalida($0) }),
                               displayedComponents: .hourAndMinute) { label("Salida") }
                    if edit.salidaIsNextDay {
                        Text(edit.salidaDayText.trimmingCharacters(in: .whitespaces))
                            .font(.footnote.weight(.semibold)).foregroundStyle(Color.ds.ink2)
                    }
                }
                .timeRow()
                .accessibilityElement(children: .combine)
            }
        }
        .dsCardBackground()
        .environment(\.timeZone, StoreClock.timeZone)
    }

    @ViewBuilder private func summary(_ edit: ShiftEdit) -> some View {
        if edit.isChanged {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                CapLabel("Vas a cambiar")
                ForEach(edit.diff, id: \.label) { figure($0.label, $0.value) }
            }
            .padding(DS.Space.s5)
            .background(Color.ds.sel.opacity(0.07), in: .rect(cornerRadius: DS.Radius.card))
            .dsCardBackground()
        } else {
            figure(edit.durationLabel, edit.durationNow).padding(.horizontal, DS.Space.s2)
        }
    }

    @ViewBuilder private func delete(_ edit: ShiftEdit) -> some View {
        if model.confirmDelete {
            DSCard {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    Text(edit.deleteTitle).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Text(edit.deleteText).font(.caption).foregroundStyle(Color.ds.ink2)
                    HStack(spacing: DS.Space.s4) {
                        choice("No", ink: Color.ds.ink, fill: Color.ds.line2) { model.confirmDelete = false }
                        choice("Eliminar", ink: Color.ds.card, fill: Color.ds.out) { Task { await model.delete() } }
                            .opacity(offline ? 0.4 : 1)
                            .disabled(offline)
                    }
                    .disabled(model.isSaving)
                }
            }
        } else {
            Button { model.confirmDelete = true } label: {
                Text("Eliminar turno").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.out)
                    .frame(maxWidth: .infinity, minHeight: DS.minTapSize).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .opacity(offline ? 0.4 : 1)
            .disabled(model.isSaving || offline)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ds.ink)
    }

    private func note(_ text: String, color: Color) -> some View {
        Text(text).font(.footnote).foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, DS.Space.s2)
    }

    private func figure(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).foregroundStyle(Color.ds.ink2)
            Spacer(minLength: DS.Space.s4)
            Text(value).monospaced().fontWeight(.semibold).foregroundStyle(Color.ds.ink)
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }

    private func choice(_ title: String, ink: Color, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(ink)
                .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
                .background(fill, in: .rect(cornerRadius: DS.Radius.ctl))
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    func timeRow() -> some View {
        padding(.horizontal, DS.Space.s5).padding(.vertical, DS.Space.s3).frame(minHeight: 52)
    }
}

// MARK: - Rango

private struct RangeSheet: View {
    let current: NominaPeriod
    let pick: (NominaPeriod) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date()
    @State private var end = Date()

    private var period: NominaPeriod? {
        NominaPeriod.range(StoreDay.today(now: start), StoreDay.today(now: end), today: .today())
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Desde", selection: $start, in: ...Date(), displayedComponents: .date)
                DatePicker("Hasta", selection: $end, in: ...Date(), displayedComponents: .date)
                if period == nil {
                    Text("La fecha de inicio debe ser anterior o igual a la de fin.").font(.footnote).foregroundStyle(Color.ds.out)
                }
            }
            .environment(\.timeZone, StoreClock.timeZone)
            .navigationTitle("Rango")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") {
                        if let period { pick(period) }
                        dismiss()
                    }
                    .disabled(period == nil)
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear {
            let b = current.bounds(today: .today())
            start = StoreDayDate.noon(b.lowerBound)
            end = StoreDayDate.noon(b.upperBound)
        }
    }
}

/// A store day as a Date at noon Mexico City, for date pickers set to the store's zone.
private enum StoreDayDate {
    static func noon(_ day: StoreDay) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = StoreClock.timeZone
        return cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) ?? Date()
    }
}
