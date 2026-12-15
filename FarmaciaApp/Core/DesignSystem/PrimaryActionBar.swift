import SwiftUI
import FarmaciaKit

// MARK: - Primary Action Bar
//
// One full-width action at the bottom of a form (tasks/inventory-forms-redesign-epic.md):
// always enabled, label never changes; a summary line above it ("12 uds × $17.90 ·
// Total $214.80", or what's missing after a failed tap). Spinner while saving, a
// checkmark once done. The inventory forms also share `.fieldError`,
// `QuantityStepper`, `MarginChips` and `OptionalHeader`.

extension Double {
    /// "$1,234.50" — the system caches format styles, unlike a NumberFormatter per call.
    var mxn: String {
        formatted(.currency(code: "MXN").locale(Locale(identifier: "es_MX")))
    }
}

struct PrimaryActionBar: View {
    let title: String
    /// Shown with a checkmark for a moment after it worked, before the sheet closes.
    let doneTitle: String
    /// "12 uds × $17.90 · Total $214.80", or what's missing after a failed tap.
    var summary: String?
    var summaryTone: Tone = .neutral
    let isSubmitting: Bool
    let isDone: Bool
    /// False: the button looks disabled (as on the Nuevo producto board) but still takes the tap, which shows
    /// what's missing on the fields.
    var isReady = true
    /// The boards' `ink` button with `card` text, instead of the app's tint.
    var ink = false
    /// The Recibir board's "Entra a {tienda}" pill above the button: where the save lands.
    var destination: String?
    /// The right side of the "Entra a" row, as the board: "+5 · $962.55".
    var destinationDetail: String?
    let action: () -> Void

    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            if let summary {
                Text(summary)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(summaryTone == .neutral ? .secondary : summaryTone.color)
                    .frame(maxWidth: .infinity)
                    .contentTransition(.numericText())
            }

            if let destination {
                HStack {
                    Label("Entra a \(destination)", systemImage: "mappin")
                        .font(.footnote)
                        .foregroundStyle(Color.ds.ink2)
                    Spacer(minLength: DS.Spacing.s)
                    if let destinationDetail {
                        Text(destinationDetail)
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Tone.positive.color)
                            .contentTransition(.numericText())
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .padding(.horizontal, 10)
                .background(Color.ds.ink.opacity(0.06), in: .rect(cornerRadius: DS.Radius.l))
                .accessibilityElement(children: .combine)
            }
            Button(action: action) {
                Group {
                    if isSubmitting {
                        ProgressView()
                            .tint(Color.ds.selInk)
                            .accessibilityLabel("Guardando")
                    } else if isDone {
                        Label(doneTitle, systemImage: "checkmark")
                    } else {
                        Text(title)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: ink ? 46 : DS.minTapSize)
                .inkLabel(ink)
                .inkBackground(ink)
            }
            .inkStyle(ink)
            .dimmed(!isReady && !isSubmitting && !isDone, missing: summary)
            .controlSize(.large)
            .buttonBorderShape(.roundedRectangle(radius: DS.Radius.l))
            // Not .disabled: it would grey out while saving. Taps are ignored instead.
            .allowsHitTesting(!isSubmitting && !isDone)
            .sensoryFeedback(.success, trigger: isDone) { _, done in done }
        }
        .padding(.horizontal, DS.Spacing.l)
        .padding(.vertical, DS.Spacing.s)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .animation(.default, value: summary)
    }
}

// Only when asked for: the other forms keep the app tint and label exactly as before.
private extension View {
    @ViewBuilder func inkLabel(_ on: Bool) -> some View {
        if on { foregroundStyle(Color.ds.card) } else { self }
    }

    /// The board's button is 46pt tall; the bordered style's own padding would make it ~56.
    @ViewBuilder func inkBackground(_ on: Bool) -> some View {
        if on { background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.l)) } else { self }
    }

    @ViewBuilder func inkStyle(_ on: Bool) -> some View {
        if on { buttonStyle(.plain) } else { buttonStyle(.borderedProminent) }
    }

    /// The board's not-ready look; VoiceOver hears what's missing.
    @ViewBuilder func dimmed(_ on: Bool, missing: String?) -> some View {
        if on { opacity(0.35).accessibilityHint(missing ?? "") } else { self }
    }
}

extension View {
    /// Pins `bar` to the bottom, and lets the form scroll clear of it. While the
    /// keyboard is up the bar fades out (it would otherwise ride up with the
    /// keyboard and cover the focused field); its space stays reserved, so
    /// nothing in the form moves — see `.formKeyboard`.
    func primaryActionBar(_ bar: PrimaryActionBar) -> some View {
        modifier(PrimaryActionBarModifier(bar: bar))
    }
}

private struct PrimaryActionBarModifier: ViewModifier {
    let bar: PrimaryActionBar
    @State private var height: CGFloat = 0
    @State private var keyboardUp = false

    func body(content: Content) -> some View {
        content
            // The bar's height plus breathing room, so the last field (Notas,
            // Descripción) doesn't sit flush against the bar.
            .contentMargins(.bottom, height + DS.Spacing.xxl, for: .scrollContent)
            .overlay(alignment: .bottom) {
                bar
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    .opacity(keyboardUp ? 0 : 1)
                    .allowsHitTesting(!keyboardUp)
                    .accessibilityHidden(keyboardUp)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                withAnimation(.keyboard(note)) { keyboardUp = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
                withAnimation(.keyboard(note)) { keyboardUp = false }
            }
    }
}

// MARK: - Previews

#Preview("Form controls") {
    @Previewable @State var qty: Int? = 12
    @Previewable @State var pick: Double? = 40
    @Previewable @FocusState var focus: Int?
    Form {
        QuantityStepper(value: $qty, unit: "unidades", focus: $focus, field: 0)
        MarginChips(
            options: PriceSuggestion.chips.map { .init(label: "\(Int($0))%", margin: $0, price: PriceSuggestion.price(cost: 12, marginPercent: $0)) },
            selected: pick,
            onSelect: { pick = $0 },
            onOther: { pick = nil },
            result: (40, 8),
            onRelease: { pick = nil }
        )
        Text("Costo").fieldError("Indica el costo unitario (0 si fue regalo)", shake: 1, field: 1)
    }
    .primaryActionBar(PrimaryActionBar(
        title: "Recibir inventario", doneTitle: "Inventario recibido",
        summary: "12 uds × $17.90 · Total $214.80", isSubmitting: false, isDone: false, action: {}
    ))
}
