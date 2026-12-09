import SwiftUI
import FarmaciaKit

// MARK: - Amount Field
//
// The form row for prices, costs and quantities: optional label, "$" prefix,
// the number, a unit ("MXN", "UDS"). Replaces the hand-built HStack each form
// repeated.
//   - Tapping anywhere on the row focuses the field; the row is at least 44pt.
//   - Backed by text, read on every keystroke (`AmountText`), so the form's
//     Crear/Guardar enables while typing. A value set from elsewhere (e.g. a
//     prefilled supplier cost) still shows up in the field.
//   - While focused and holding a value, a ⊗ inside the row empties it — the
//     iOS clear button (`clearButtonMode = .whileEditing`), so idle rows stay
//     clean. Not on the centered quantity hero, which has its own −/+.

struct AmountField<Field: Hashable, Value: AmountValue>: View {
    private let label: String?
    private let prefix: String?
    private let unit: String?
    @Binding private var value: Value?
    private let focus: FocusState<Field?>.Binding
    private let field: Field
    private let alignment: TextAlignment?
    /// Shown when empty instead of the plain "0.00" (e.g. the previous cost).
    private let prompt: String?
    /// False on the quantity hero: it has its own −/+ and quick adds.
    private let clearable: Bool

    @State private var text = ""

    /// Money (`Double`, decimal pad) or a whole-number quantity (`Int`, number pad).
    init(
        _ label: String? = nil,
        prefix: String? = nil,
        unit: String? = nil,
        value: Binding<Value?>,
        focus: FocusState<Field?>.Binding,
        field: Field,
        alignment: TextAlignment? = nil,
        prompt: String? = nil,
        clearable: Bool = true
    ) {
        self.clearable = clearable
        self.label = label
        self.prefix = prefix
        self.unit = unit
        self._value = value
        self.focus = focus
        self.field = field
        self.alignment = alignment
        self.prompt = prompt
    }

    private var showsClearButton: Bool {
        clearable && alignment != .center && focus.wrappedValue == field && !text.isEmpty
    }

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            if let label {
                Text(label)
            }
            if let prefix {
                Text(prefix)
                    .foregroundStyle(.secondary)
            }
            TextField(prompt ?? Value.placeholder, text: $text)
                .keyboardType(Value.keyboard)
                .multilineTextAlignment(alignment ?? (label == nil ? .leading : .trailing))
                .focused(focus, equals: field)
            if showsClearButton {
                Button("Borrar", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.borderless)
                    .transition(.opacity)
            }
            if let unit {
                Text(unit)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: DS.minTapSize)
        .animation(.default, value: showsClearButton)
        .contentShape(.rect)
        .onTapGesture { focus.wrappedValue = field }
        .id(field)  // .formKeyboard scrolls the focused row into place
        .onChange(of: text) { _, newText in
            value = Value(parsing: newText)
        }
        .onChange(of: value, initial: true) { _, newValue in
            // Only rewrite the text for changes made elsewhere; while typing,
            // "12." already parses to the same value and stays as typed.
            if Value(parsing: text) != newValue {
                text = AmountText.string(from: newValue?.amount)
            }
        }
    }
}
