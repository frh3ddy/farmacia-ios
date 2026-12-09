import SwiftUI
import FarmaciaKit

// MARK: - Información del producto
//
// Board: docs/design/boards/NewProduct.dc.html ("Product info (non-medicine)"). A collapsible card, open by default:
// header (title, "Marca, color, tamaño y más", chevron), then the category's fields from ATTRS (text, chips, color
// swatches, a count or an amount with its unit and quick counts), the custom rows, and Agregar atributo with up to 4
// key chips. What each field saves as, and the limits, live in FarmaciaKit `NewProductInfoDraft`.

struct ProductInfoCard<Field: Hashable>: View {
    @Binding var draft: NewProductInfoDraft
    @Binding var isExpanded: Bool
    /// GET /products/attribute-keys for the category (template first); empty falls back to the board's chips.
    let keys: [String]
    let focus: FocusState<Field?>.Binding
    let field: (NewProductInfoDraft.Field) -> Field

    @ScaledMetric private var countWidth: CGFloat = 64
    @ScaledMetric private var unitWidth: CGFloat = 84
    @ScaledMetric private var keyWidth: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if isExpanded {
                ForEach(draft.fields, id: \.key) { info in
                    CardRule()
                    row(info)
                }
                ForEach($draft.custom.rows) { $row in
                    CardRule()
                    customRow($row)
                }
                CardRule()
                addRow
                if let error = cardError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(Color.ds.out)
                        .padding(.horizontal, DS.Space.s5)
                        .padding(.bottom, DS.Space.s3)
                }
            }
        }
        .dsCardBackground()
    }

    /// The card's problem when it isn't one a custom row already shows.
    private var cardError: String? {
        guard let error = draft.error, !draft.custom.rows.contains(where: { draft.error(for: $0) != nil }) else { return nil }
        return error
    }

    private var header: some View {
        Button {
            withAnimation(.snappy) { isExpanded.toggle() }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text("Información del producto")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                    Text(draft.summary)
                        .font(.caption)
                        .foregroundStyle(Color.ds.faint)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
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
        .accessibilityHint(isExpanded ? "Cierra la información del producto" : "Abre la información del producto")
    }

    // MARK: Fields

    @ViewBuilder
    private func row(_ info: ProductInfoField) -> some View {
        let value = draft[info.key]
        switch info.kind {
        case .text(let placeholder):
            BoardCell(info.label) {
                TextField(info.label, text: $draft[info.key], prompt: Text(placeholder))
                    .textInputAutocapitalization(.words)
                    .formField(field(.value(info.key)), focus: focus)
                    .frame(minHeight: 30)
            }
        case .chips(let options):
            BoardCell(info.label) {
                FlowLayout(spacing: DS.Space.s2) {
                    ForEach(options, id: \.self) { option in
                        BoardChip(title: option, isOn: value == option) { draft.toggle(info.key, option) }
                            .accessibilityLabel("\(info.label): \(option)")
                    }
                }
            }
        case .color:
            BoardCell(value.isEmpty ? info.label : "\(info.label) · \(value)") {
                FlowLayout(spacing: 2) {
                    ForEach(NewProductInfoDraft.colors, id: \.self) { name in
                        swatch(name, isOn: value == name) { draft.toggle(info.key, name) }
                    }
                }
                .padding(.leading, -8)
            }
        case .count(let quick):
            BoardCell(info.label) {
                // As the stock card: ViewThatFits shows one branch, so the field's focus binding lives once.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        countField(info)
                        pzas
                        quickCounts(info, quick)
                    }
                    // Accessibility sizes: the field and "pzas" on one line, the quick counts under them.
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            countField(info)
                            pzas
                            Spacer(minLength: 0)
                        }
                        quickCounts(info, quick)
                    }
                }
            }
        case .amount(let units, let quick):
            BoardCell(info.label) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        countField(info)
                        unitMenu(info, units)
                        quickCounts(info, quick[draft[unit: info.key]] ?? [])
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            countField(info)
                            unitMenu(info, units)
                            Spacer(minLength: 0)
                        }
                        quickCounts(info, quick[draft[unit: info.key]] ?? [])
                    }
                }
            }
        }
    }

    private func countField(_ info: ProductInfoField) -> some View {
        TextField(info.label, text: $draft[info.key], prompt: Text("0"))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .formField(field(.value(info.key)), focus: focus)
            .frame(width: countWidth - 20)
            .boardInput()
    }

    private var pzas: some View {
        Text("pzas")
            .font(.footnote)
            .foregroundStyle(Color.ds.ink2)
    }

    private func unitMenu(_ info: ProductInfoField, _ units: [String]) -> some View {
        BoardMenu(label: "Unidad", value: draft[unit: info.key], isPlaceholder: false, filled: true) {
            Picker("Unidad", selection: $draft[unit: info.key]) {
                ForEach(units, id: \.self) { Text($0).tag($0) }
            }
        }
        .frame(width: unitWidth)
    }

    private func quickCounts(_ info: ProductInfoField, _ quick: [Int]) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            ForEach(quick, id: \.self) { n in
                BoardChip(title: "\(n)", isOn: draft[info.key] == String(n), fills: true) { draft[info.key] = String(n) }
            }
        }
    }

    private func swatch(_ name: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(Self.swatchFill(name))
                .overlay { Circle().strokeBorder(Color.ds.line, lineWidth: isOn ? 0 : 1) }
                .frame(width: 26, height: 26)
                .padding(2)
                .overlay { if isOn { Circle().strokeBorder(Color.ds.ink, lineWidth: 2) } }
                .frame(width: DS.minTapSize, height: DS.minTapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Color: \(name)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// The board's COLORS; Surtido is its four-color wheel.
    private static func swatchFill(_ name: String) -> AnyShapeStyle {
        func rgb(_ hex: UInt32) -> Color {
            Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }
        switch name {
        case "Azul": return AnyShapeStyle(rgb(0x2F6FD6))
        case "Rosa": return AnyShapeStyle(rgb(0xE889B4))
        case "Verde": return AnyShapeStyle(rgb(0x3FA66A))
        case "Morado": return AnyShapeStyle(rgb(0x8A5CC7))
        case "Rojo": return AnyShapeStyle(rgb(0xD6453D))
        case "Amarillo": return AnyShapeStyle(rgb(0xF2C94C))
        case "Negro": return AnyShapeStyle(rgb(0x1D1E20))
        case "Blanco": return AnyShapeStyle(Color.white)
        case "Gris": return AnyShapeStyle(rgb(0x9AA0A6))
        default:
            let colors = [rgb(0x2F6FD6), rgb(0xE889B4), rgb(0x3FA66A), rgb(0xF2C94C)]
            return AnyShapeStyle(AngularGradient(stops: colors.enumerated().flatMap { i, c in
                [Gradient.Stop(color: c, location: Double(i) / 4), Gradient.Stop(color: c, location: Double(i + 1) / 4)]
            }, center: .center))
        }
    }

    // MARK: Custom attributes

    private func customRow(_ row: Binding<AttributeEditDraft.Row>) -> some View {
        let key = row.wrappedValue.key
        return VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(spacing: 6) {
                TextField("Nombre del atributo", text: row.key, prompt: Text("Atributo"))
                    .font(.footnote.weight(.semibold))
                    .textInputAutocapitalization(.sentences)
                    .formField(field(.attributeKey(row.wrappedValue.id)), focus: focus)
                    .frame(width: keyWidth - 20)
                    .boardInput()
                TextField(key.isEmpty ? "Valor" : "Valor de \(key)", text: row.value, prompt: Text("Valor"))
                    .formField(field(.attributeValue(row.wrappedValue.id)), focus: focus)
                    .frame(maxWidth: .infinity)
                    .boardInput()
                Button(key.isEmpty ? "Quitar atributo" : "Quitar \(key)", systemImage: "xmark") {
                    draft.custom.remove(id: row.wrappedValue.id)
                }
                .labelStyle(.iconOnly)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ds.muted)
                .frame(width: 32, height: DS.minTapSize)
                .contentShape(.rect)
                .buttonStyle(.plain)
            }
            if let error = draft.error(for: row.wrappedValue) {
                Text(error).font(.caption).foregroundStyle(Color.ds.out)
            }
        }
        .padding(.horizontal, DS.Space.s5)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var addRow: some View {
        if draft.canAdd {
            FlowLayout(spacing: 5) {
                Button {
                    draft.add()
                } label: {
                    Label("Agregar atributo", systemImage: "plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                        .frame(minHeight: DS.minTapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, DS.Space.s1)
                ForEach(draft.suggestions(keys), id: \.self) { key in
                    Button {
                        draft.add(key: key)
                    } label: {
                        Text("+ \(key)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.ds.ink2)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 28)
                            .overlay(Capsule().strokeBorder(Color.ds.line))
                            .frame(minHeight: DS.minTapSize)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Agregar atributo \(key)")
                }
            }
            .padding(.horizontal, DS.Space.s5)
            .padding(.top, 2)
            .padding(.bottom, 6)
        } else {
            Text("Máximo \(AttributeEditDraft.maxCount) atributos por producto")
                .font(.caption)
                .foregroundStyle(Color.ds.faint)
                .padding(.horizontal, DS.Space.s5)
                .padding(.vertical, DS.Space.s3)
        }
    }
}
