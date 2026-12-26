import SwiftUI
import FarmaciaKit

/// Board Widget, its settings screen: the permission, and whether a reminder says how much.
struct RemindersView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var center = PaymentReminderCenter.shared

    var body: some View {
        AlertListScreen(title: "Avisos", intro: "Los programa la app en este teléfono y siguen a la última persona que entró con su PIN.", reload: { await center.readStatus() }) {
            VStack(alignment: .leading, spacing: DS.Space.s5) {
                if center.status == .notDetermined { ask }
                if center.status == .denied { denied }
                settings
                Text("Se ponen al día cuando abres la app. La nómina nunca dice cuánto.")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }
            .padding(.top, DS.Space.s5)
        }
        // Back from iOS Settings.
        .task(id: scenePhase) { await center.readStatus() }
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            Text("¿Te avisamos antes de que venzan?").font(.headline).foregroundStyle(Color.ds.ink)
            Text("Renta, luz, nómina y los demás recurrentes. Llegan a este teléfono a las 9:00 a.m., aunque la app esté cerrada.")
                .font(.footnote)
                .foregroundStyle(Color.ds.ink2)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Space.s4) { buttons }
                VStack(spacing: DS.Space.s4) { buttons }
            }
            .controlSize(.large)
            Text("Después iOS te pregunta si permites notificaciones.").font(.caption).foregroundStyle(Color.ds.muted)
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCardBackground()
    }

    @ViewBuilder private var buttons: some View {
        Button {
            Task { if await center.allow() { center.refresh() } }
        } label: { Text("Activar avisos").frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent)
            .tint(Color.ds.ink)
            .foregroundStyle(Color.ds.card)
        Button("Ahora no") { dismiss() }.buttonStyle(.bordered)
    }

    private var denied: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            StatusLabel("Los avisos están apagados en iOS", tone: .caution).font(.subheadline.weight(.semibold))
            Text("Actívalos en los Ajustes del iPhone. Mientras tanto, lo pendiente sigue en Gastos › Por pagar.")
                .font(.footnote)
                .foregroundStyle(Color.ds.ink2)
            Button("Abrir Ajustes del iPhone") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .frame(minHeight: DS.minTapSize)
        }
        .padding(DS.Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCardBackground()
    }

    private var settings: some View {
        VStack(spacing: 0) {
            value("Avisos de pagos", center.statusText, center.status == .denied ? Tone.caution.color : Color.ds.ink)
            CardRule()
            value("Hora", "9:00 a.m.", Color.ds.ink)
            CardRule()
            Toggle(isOn: $center.showsAmounts) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Montos en los avisos").font(.subheadline).fontWeight(.semibold).foregroundStyle(Color.ds.ink)
                    Text("Apagado: en la pantalla bloqueada se ve qué vence, no cuánto.").font(.caption).foregroundStyle(Color.ds.muted)
                }
            }
            .padding(DS.Space.s5)
        }
        .dsCardBackground()
    }

    private func value(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: DS.Space.s4) {
            Text(title).fontWeight(.semibold).foregroundStyle(Color.ds.ink)
            Spacer(minLength: 0)
            Text(value).foregroundStyle(color)
        }
        .font(.subheadline)
        .padding(.horizontal, DS.Space.s5)
        .frame(minHeight: DS.minTapSize)
        .accessibilityElement(children: .combine)
    }
}
