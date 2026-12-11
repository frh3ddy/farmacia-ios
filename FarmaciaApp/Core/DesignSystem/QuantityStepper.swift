import SwiftUI
import FarmaciaKit

// MARK: - Quantity Stepper

/// The hero quantity: big centered number (typeable), −/+ either side.
struct QuantityStepper<Field: Hashable>: View {
    @Binding var value: Int?
    /// Under the number: "unidades", "cajas".
    let unit: String
    let focus: FocusState<Field?>.Binding
    let field: Field
    /// + stops here (e.g. the store's stock); nil: no limit. Typing past it isn't clamped.
    var maximum: Int? = nil
    /// The boards' look (Nuevo producto, Recibir): big monospaced number, rounded-square buttons.
    var board = false

    /// ± taps only: typing, or Unidades/Cajas swapping the bound value, stays silent.
    @State private var ups = 0
    @State private var downs = 0

    private var current: Int { value ?? 0 }
    private var atMaximum: Bool { maximum.map { current >= $0 } ?? false }

    var body: some View {
        HStack(spacing: DS.Spacing.l) {
            stepButton("Restar uno", systemImage: "minus") {
                value = max(0, current - 1)
                downs += 1
            }
                .disabled(current <= 0)

            VStack(spacing: 0) {
                AmountField(value: $value, focus: focus, field: field, alignment: .center)
                    .font(board ? .largeTitle.monospaced().weight(.medium) : .system(.largeTitle, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .accessibilityLabel("Cantidad en \(unit)")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: if !atMaximum { value = current + 1 }
                        case .decrement: value = max(0, current - 1)
                        @unknown default: break
                        }
                    }
                Text(unit)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            stepButton("Sumar uno", systemImage: "plus") {
                value = current + 1
                ups += 1
            }
                .disabled(atMaximum)
        }
        .sensoryFeedback(.increase, trigger: ups)
        .sensoryFeedback(.decrease, trigger: downs)
        .padding(.vertical, DS.Spacing.s)
    }

    @ViewBuilder
    private func stepButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        if board {
            Button(action: action) {
                Image(systemName: systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                    .frame(width: DS.minTapSize, height: DS.minTapSize)
                    .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.ctl))
                    .contentShape(.rect(cornerRadius: DS.Radius.ctl))
            }
            .buttonStyle(.plain)
            .buttonRepeatBehavior(.enabled)
            .accessibilityLabel(title)
        } else {
            roundStepButton(title, systemImage: systemImage, action: action)
        }
    }

    private func roundStepButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.title2.weight(.semibold))
            .frame(width: 48, height: 48)
            .background(.fill.secondary, in: .circle)
            .buttonStyle(.borderless)
            .buttonRepeatBehavior(.enabled)
    }
}
