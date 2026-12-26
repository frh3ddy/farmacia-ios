import SwiftUI
import FarmaciaKit

/// Board Ajustes, "Reglas de {sucursal}": the owner moves each number and saves them together; the manager reads them.
struct StockRulesCard: View {
    @Binding var draft: StockRulesDraft
    let isEditable: Bool
    let isSaving: Bool
    let error: String?
    let discard: () -> Void
    let save: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(StockRule.allCases, id: \.self) { rule in
                if rule != StockRule.allCases.first { CardRule() }
                row(rule)
            }
            if isEditable && draft.hasChanges {
                CardRule()
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    if let error {
                        StatusLabel(error, tone: .critical).font(.caption)
                    }
                    HStack(spacing: DS.Space.s4) {
                        Button("Descartar", action: discard)
                            .buttonStyle(.bordered)
                        Button(action: save) {
                            Text(isSaving ? "Guardando…" : "Guardar").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.ds.ink)
                        .foregroundStyle(Color.ds.card)
                    }
                    .controlSize(.large)
                }
                .padding(DS.Space.s5)
            }
        }
        .disabled(isSaving)
        .dsCardBackground()
    }

    private func row(_ rule: StockRule) -> some View {
        let value = draft.value(rule), effect = draft.effect(rule)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s3)) : AnyLayout(HStackLayout(spacing: DS.Space.s4))
        return VStack(alignment: .leading, spacing: DS.Space.s3) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.label)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                    Text(rule.hint(value))
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isEditable {
                    HStack(spacing: DS.Space.s2) {
                        button("minus", rule, up: false)
                        number(rule, value, isChanged: effect != nil).frame(minWidth: 44)
                        button("plus", rule, up: true)
                    }
                } else {
                    number(rule, value, isChanged: false)
                }
            }
            if let effect {
                Label(effect, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(Color.ds.ink2)
            }
        }
        .padding(DS.Space.s5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rule.label)
        .accessibilityValue(rule.text(value))
        .accessibilityHint([rule.hint(value), effect].compactMap(\.self).joined(separator: " "))
        .accessibilityAdjustableAction { direction in
            guard isEditable else { return }
            draft.step(rule, up: direction == .increment)
        }
    }

    private func number(_ rule: StockRule, _ value: Int, isChanged: Bool) -> some View {
        Text(rule.text(value))
            .font(.body)
            .fontWeight(.medium)
            .monospacedDigit()
            .foregroundStyle(isChanged ? Tone.info.color : Color.ds.ink)
    }

    private func button(_ systemImage: String, _ rule: StockRule, up: Bool) -> some View {
        Button { draft.step(rule, up: up) } label: {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink)
                .frame(width: DS.minTapSize, height: DS.minTapSize)
                .background(Color.ds.line2, in: .rect(cornerRadius: DS.Radius.m))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!draft.canStep(rule, up: up))
        .opacity(draft.canStep(rule, up: up) ? 1 : 0.4)
    }
}
