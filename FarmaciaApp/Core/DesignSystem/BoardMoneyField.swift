import SwiftUI
import FarmaciaKit

// MARK: - Board Money Field
//
// Nuevo producto's Costo / Precio (docs/design/boards/NewProduct.dc.html): "$" + cents typed from the right, a
// filled field turns "fresh" (tinted) on focus so the first digit starts a new amount, and ⊗ empties it. The
// rules are FarmaciaKit `CentsEntry`; this view only shows them.

struct BoardMoneyField<Field: Hashable>: View {
    /// "Costo", "Precio": what VoiceOver reads; the ⊗ is "Borrar costo" / "Borrar precio".
    let title: String
    @Binding var value: Double?
    let focus: FocusState<Field?>.Binding
    let field: Field

    @State private var entry = CentsEntry(value: nil)

    private var isFocused: Bool { focus.wrappedValue == field }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text("$")
                .foregroundStyle(Color.ds.faint)
                .accessibilityHidden(true)
            // A Binding, not @State + onChange: every edit goes through the cents rule before it shows.
            TextField(title, text: Binding(get: { entry.display }, set: { entry.type($0) }), prompt: Text("0.00"))
                .keyboardType(.numberPad)
                .focused(focus, equals: field)
                .padding(.horizontal, 2)
                .boardFocus(entry.isFresh, radius: 4)
                .accessibilityLabel(title)
                .accessibilityHint(entry.isFresh ? "Se reemplaza al escribir" : "")
            if !entry.digits.isEmpty {
                Button("Borrar \(title.lowercased())", systemImage: "xmark.circle.fill") { entry.clear() }
                    .labelStyle(.iconOnly)
                    .font(.body)
                    .foregroundStyle(Color.ds.faint)
                    .frame(width: DS.minTapSize, height: DS.minTapSize)
                    .contentShape(.rect)
                    .buttonStyle(.borderless)
                    .padding(.vertical, -DS.Space.s5)
            }
        }
        .font(.title3.monospaced().weight(.medium))
        .frame(minHeight: DS.minTapSize)
        .contentShape(.rect)
        .onTapGesture { focus.wrappedValue = field }
        .id(field)  // .formKeyboard scrolls the focused row into place
        .onChange(of: isFocused) { _, focused in
            if focused { entry.focus() } else { entry.blur() }
        }
        .onChange(of: entry.digits) {
            value = entry.value.map { NSDecimalNumber(decimal: $0).doubleValue }
        }
        .preference(key: MoneyFieldFocused.self, value: isFocused)
        .onReceive(NotificationCenter.default.publisher(for: .appendDoubleZero)) { _ in
            if isFocused { entry.doubleZero() }
        }
        // A value set from elsewhere (a margin chip's price, a cleared form) shows up in the field.
        .onChange(of: value, initial: true) { _, newValue in
            let incoming = CentsEntry(value: newValue)
            if incoming.digits != entry.digits { entry = incoming }
        }
    }
}

/// True while a money field is being typed in, so the keyboard bar offers "00" (the number pad has no spare key).
struct MoneyFieldFocused: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension Notification.Name {
    static let appendDoubleZero = Notification.Name("appendDoubleZero")
}
