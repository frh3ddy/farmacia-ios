import SwiftUI
import FarmaciaKit

// MARK: - Información del medicamento
//
// Board: docs/design/boards/NewProduct.dc.html ("Medicine info"). A collapsible card: header (title, summary,
// FALTA chip, chevron), then principio(s) activo(s) (name / dosis / unidad / ×), Forma | Vía, Presentación (box
// chips, cantidad + unidad + quick counts, "Se guarda como"), Laboratorio, Marcas conocidas. The rules (gaps,
// summary, preview, request body) live in FarmaciaKit `MedicationInfoDraft`.

struct MedicationInfoCard<Field: Hashable>: View {
    @Binding var draft: MedicationInfoDraft
    @Binding var isExpanded: Bool
    /// FORM / ROUTE raw values (GET /products/medication-options, or the documented lists).
    let forms: [String]
    let routes: [String]
    /// Shown under the card, e.g. why it isn't saved without the right category.
    var footer: String?
    /// The form's focus, so the card's fields join its keyboard bar (‹ › Listo) and scroll-into-place.
    let focus: FocusState<Field?>.Binding
    /// The form's case for each of the card's fields (`MedicationInfoDraft.fieldOrder`).
    let field: (MedicationInfoDraft.Field) -> Field
    /// "Detectado del nombre" (MedicationSuggestion): Editar's button or Nuevo producto's offer; hidden once a
    /// detected field shows its badge.
    var detection: Detection?

    enum Detection {
        /// Editar: asks the server on tap; `note` = "No se pudo detectar" and the like.
        case detect(isRunning: Bool, note: String?, run: () -> Void)
        /// Nuevo producto: a suggestion is waiting; nothing fills until "Usar".
        case offer(use: () -> Void)
    }

    // The board's fixed widths, scaled with Dynamic Type; rows wrap when they still don't fit.
    /// The name's ideal width, fixed so typing a long name doesn't flip the row to its stacked layout.
    @ScaledMetric private var nameIdealWidth: CGFloat = 110
    @ScaledMetric private var doseWidth: CGFloat = 58
    @ScaledMetric private var unitWidth: CGFloat = 74
    @ScaledMetric private var countWidth: CGFloat = 64
    @ScaledMetric private var presentationUnitWidth: CGFloat = 112

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: 0) {
                header
                if isExpanded {
                    detectionLine
                    CardRule()
                    ingredients
                    CardRule()
                    formAndRoute
                    CardRule()
                    presentation
                    CardRule()
                    textRow("Laboratorio", prompt: "Laboratorio fabricante", text: $draft.lab, field: .lab)
                    CardRule()
                    textRow("Marcas conocidas", prompt: "Separadas por coma", text: $draft.brands, field: .brands)
                }
            }
            .dsCardBackground()
            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(Color.ds.faint)
                    .padding(.horizontal, DS.Space.s5)
            }
        }
    }

    private var header: some View {
        Button {
            withAnimation(.snappy) { isExpanded.toggle() }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text("Información del medicamento")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                    Text(draft.summary)
                        .font(.caption)
                        .foregroundStyle(Color.ds.faint)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let gap = draft.gapLabel {
                    Text(gap)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.ds.out)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.ds.out.opacity(0.09), in: .capsule)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ds.muted)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .padding(.horizontal, DS.Space.s5)
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? "Abierto" : "Cerrado")
        .accessibilityHint(isExpanded ? "Cierra la información del medicamento" : "Abre la información del medicamento")
    }

    // MARK: Detectado del nombre

    private func title(_ base: String, _ detected: MedicationInfoDraft.Detected) -> String {
        draft.detected.contains(detected) ? "\(base) · Detectado" : base
    }

    @ViewBuilder private var detectionLine: some View {
        if let label = draft.detectionLabel {
            detectionRow { badge(label) }
        } else {
            switch detection {
            case .detect(let isRunning, let note, let run):
                detectionRow {
                    Button(action: run) {
                        badge(isRunning ? "Detectando…" : "Detectar del nombre", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(.plain)
                    .disabled(isRunning)
                    if let note {
                        Text(note).font(.caption).foregroundStyle(Color.ds.faint)
                    }
                }
            case .offer(let use):
                detectionRow {
                    badge("Detectado del nombre · verifícalo")
                    Button("Usar", action: use)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                        .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize)
                        .contentShape(.rect)
                        .buttonStyle(.plain)
                }
            case nil:
                EmptyView()
            }
        }
    }

    /// The board's `sep` line under the header (padding 10 12 0).
    private func detectionRow(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: DS.Space.s3) { content() }
            .frame(maxWidth: .infinity, minHeight: DS.minTapSize, alignment: .leading)
            .padding(.horizontal, DS.Space.s5)
            .padding(.top, 4)
    }

    private func badge(_ text: String, systemImage: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.ds.low)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.ds.low.opacity(0.09), in: .capsule)
    }

    // MARK: Principio(s) activo(s)

    private var ingredients: some View {
        BoardCell(title("Principio(s) activo(s)", .principios)) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach($draft.rows) { $row in
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            nameField($row)
                            doseField($row)
                            unitMenu($row)
                            removeButton(row)
                        }
                        // Large text: the name gets its own line, dosis and unidad go under it.
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                nameField($row)
                                removeButton(row)
                            }
                            HStack(spacing: 6) {
                                doseField($row)
                                unitMenu($row)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
                Button {
                    draft.addRow()
                } label: {
                    Label("Agregar principio activo", systemImage: "plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                        .frame(minHeight: DS.minTapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func nameField(_ row: Binding<MedicationInfoDraft.Row>) -> some View {
        TextField("Principio activo", text: row.name, prompt: Text("Paracetamol"))
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .formField(field(.name(row.wrappedValue.id)), focus: focus)
            .frame(idealWidth: nameIdealWidth, maxWidth: .infinity)
            .boardInput()
    }

    private func doseField(_ row: Binding<MedicationInfoDraft.Row>) -> some View {
        TextField("Dosis", text: row.dose, prompt: Text("500"))
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .formField(field(.dose(row.wrappedValue.id)), focus: focus)
            .frame(width: doseWidth - 20)
            .boardInput()
    }

    private func unitMenu(_ row: Binding<MedicationInfoDraft.Row>) -> some View {
        BoardMenu(label: "Unidad", value: row.wrappedValue.unit, isPlaceholder: false, filled: true) {
            Picker("Unidad", selection: row.unit) {
                ForEach(MedicationInfoDraft.doseUnits, id: \.self) { Text($0).tag($0) }
            }
        }
        .frame(width: unitWidth)
    }

    private func removeButton(_ row: MedicationInfoDraft.Row) -> some View {
        Button("Quitar principio activo", systemImage: "xmark") { draft.remove(id: row.id) }
            .labelStyle(.iconOnly)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.ds.muted)
            .frame(width: DS.minTapSize, height: DS.minTapSize)
            .contentShape(.rect)
            .buttonStyle(.plain)
    }

    // MARK: Forma | Vía

    private var formAndRoute: some View {
        HStack(spacing: 0) {
            BoardCell(title("Forma", .form)) {
                BoardMenu(label: "Forma", value: draft.form.isEmpty ? "Sin especificar" : MedicationLabels.form(draft.form),
                          isPlaceholder: draft.form.isEmpty) {
                    Picker("Forma", selection: $draft.form) {
                        Text("Sin especificar").tag("")
                        ForEach(forms, id: \.self) { Text(MedicationLabels.form($0)).tag($0) }
                    }
                }
            }
            CardRule(vertical: true)
            BoardCell(title("Vía", .route)) {
                BoardMenu(label: "Vía", value: draft.route.isEmpty ? "Sin especificar" : MedicationLabels.route(draft.route),
                          isPlaceholder: draft.route.isEmpty) {
                    Picker("Vía", selection: $draft.route) {
                        Text("Sin especificar").tag("")
                        ForEach(routes, id: \.self) { Text(MedicationLabels.route($0)).tag($0) }
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Presentación

    private var presentation: some View {
        BoardCell("Presentación") {
            VStack(alignment: .leading, spacing: 0) {
                FlowLayout(spacing: DS.Space.s2) {
                    ForEach(MedicationInfoDraft.boxes, id: \.self) { box in
                        BoardChip(title: box, isOn: draft.box == box) { draft.toggleBox(box) }
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        countField
                        presentationUnitMenu
                        quickCounts
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            countField
                            presentationUnitMenu
                            Spacer(minLength: 0)
                        }
                        quickCounts
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Se guarda como")
                        .font(.caption)
                        .foregroundStyle(Color.ds.faint)
                    Text(draft.preview)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(draft.presentation == nil ? Color.ds.faint : Color.ds.ink)
                }
                .padding(.top, DS.Space.s1)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var countField: some View {
        TextField("Cantidad por presentación", text: $draft.count, prompt: Text("20"))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .formField(field(.count), focus: focus)
            .frame(width: countWidth - 20)
            .boardInput()
    }

    private var presentationUnitMenu: some View {
        BoardMenu(label: "Unidad de la presentación",
                  value: draft.presentationUnit.isEmpty ? "unidad" : draft.presentationUnit,
                  isPlaceholder: draft.presentationUnit.isEmpty, filled: true) {
            Picker("Unidad de la presentación", selection: $draft.presentationUnit) {
                Text("unidad").tag("")
                ForEach(MedicationInfoDraft.presentationUnits, id: \.self) { Text($0).tag($0) }
            }
        }
        .frame(width: presentationUnitWidth)
    }

    private var quickCounts: some View {
        HStack(spacing: DS.Spacing.xs) {
            ForEach(draft.quickCounts, id: \.self) { n in
                BoardChip(title: "\(n)", isOn: draft.count == String(n), fills: true) { draft.count = String(n) }
                    .accessibilityLabel([String(n), draft.presentationUnit].filter { !$0.isEmpty }.joined(separator: " "))
            }
        }
    }

    // MARK: Rows

    private func textRow(_ title: String, prompt: String, text: Binding<String>,
                         field: MedicationInfoDraft.Field) -> some View {
        BoardCell(title) {
            TextField(title, text: text, prompt: Text(prompt))
                .textInputAutocapitalization(.words)
                .formField(self.field(field), focus: focus)
                .frame(minHeight: 30)
        }
    }
}
