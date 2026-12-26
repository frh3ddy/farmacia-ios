import SwiftUI
import FarmaciaKit

/// Board Widget, its settings screen: the permission, and whether a reminder says how much.
struct RemindersView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var authManager: AuthManager
    @State private var center = PaymentReminderCenter.shared

    var body: some View {
        AlertListScreen(title: "Avisos y widget", intro: "Viven en este teléfono y siguen a la última persona que entró con su PIN.", reload: { await center.readStatus() }) {
            VStack(alignment: .leading, spacing: DS.Space.s5) {
                if center.status == .notDetermined { ask }
                if center.status == .denied { denied }
                settings
                Text("Se ponen al día cuando abres la app, y el widget dice cuándo fue. La nómina nunca dice cuánto. Para ponerlo, mantén presionada la pantalla de inicio y busca Farmacia.")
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
            Text("Actívalos en los Ajustes del iPhone. Mientras tanto, lo pendiente sigue en Gastos › Por pagar y en el widget.")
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
            if authManager.isOwner, authManager.availableLocations.count > 1 {
                VStack(alignment: .leading, spacing: DS.Space.s3) {
                    Text("Sucursal en el widget").font(.subheadline).fontWeight(.semibold).foregroundStyle(Color.ds.ink)
                    Picker("Sucursal en el widget", selection: $center.widgetStoreId) {
                        ForEach(authManager.availableLocations, id: \.id) { Text(DueWidget.short($0.name)).tag(String?.some($0.id)) }
                        Text("Las dos").tag(String?.none)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(DS.Space.s5)
                CardRule()
            }
            Toggle(isOn: $center.showsAmounts) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Montos en la pantalla bloqueada").font(.subheadline).fontWeight(.semibold).foregroundStyle(Color.ds.ink)
                    Text("Apagado: se ve qué vence, no cuánto. Vale para los avisos y el widget.").font(.caption).foregroundStyle(Color.ds.muted)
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
