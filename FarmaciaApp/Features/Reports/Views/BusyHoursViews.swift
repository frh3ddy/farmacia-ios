import SwiftUI
import FarmaciaKit

/// Loads busy hours for the current store; what to show is `BusyHoursLoad` (FarmaciaKit).
@MainActor @Observable
final class BusyHoursLoader {
    private var progress = BusyHoursLoad()
    var state: BusyHoursLoad.State { progress.state }

    func load(locationId: String?, days: Int) async {
        guard let ticket = progress.begin(locationId: locationId, days: days), let locationId else { return }
        let fresh = await APIClient.shared.busyHours(locationId: locationId, days: days)
        // Cancelled (the view went away, or a refresh was abandoned): not a failure, and no
        // longer in flight, so another load's failure can show.
        guard !Task.isCancelled else {
            progress.cancel(ticket)
            return
        }
        // An answer for an earlier store or period is dropped by its ticket.
        progress.finish(fresh, for: ticket)
    }
}

/// Board Horas pico: orders per weekday and hour at the session's store, from Square's sales history.
/// Owner and manager only (the API refuses the rest).
struct BusyHoursReportView: View {
    @EnvironmentObject private var authManager: AuthManager
    @State private var loader = BusyHoursLoader()
    @State private var days = 90
    @State private var tapped: TappedHour?

    private struct TappedHour: Equatable {
        let day: Int
        let hour: Int
    }

    private var intro: String {
        "Cuántos pedidos se cobran en \(authManager.currentLocation?.name ?? "la sucursal") cada día y hora. Sirve para armar turnos y saber cuándo recibir mercancía."
    }

    var body: some View {
        AlertListScreen(title: "Horas pico", intro: intro, reload: load) {
            Picker("Periodo", selection: $days) {
                Text("30 días").tag(30)
                Text("90 días").tag(90)
                Text("1 año").tag(365)
                Text("2 años").tag(730)
            }
            .pickerStyle(.segmented)
            .padding(.top, DS.Space.s5)
            switch loader.state {
            case .loaded(let response): figures(BusyHours(cells: response.cells), timezone: response.timezone)
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Space.s7)
            case .failed: AlertFailure()
            case .noStore: ContentUnavailableView("Elige una sucursal", systemImage: "building.2")
            }
        }
        .task(id: "\(authManager.currentLocation?.id ?? "")-\(days)") { await load() }
        .sensoryFeedback(.selection, trigger: tapped)
        .onChange(of: days) { tapped = nil }
        .onChange(of: authManager.currentLocation?.id) { tapped = nil }
    }

    private func load() async {
        await loader.load(locationId: authManager.currentLocation?.id, days: days)
    }

    @ViewBuilder private func figures(_ busy: BusyHours, timezone: String) -> some View {
        if busy.isEmpty {
            ContentUnavailableView("Sin pedidos", systemImage: "clock",
                                   description: Text("No se cobró ningún pedido en este periodo."))
        } else {
            SectionHeader("Las horas con más pedidos")
            topSlots(busy.topSlots)
            SectionHeader("Por día y hora")
            grid(busy, timezone: timezone)
        }
        Text("Cuenta cada pedido cobrado una vez, sea de productos, montos libres o Yastás. Lo ven el dueño y el encargado.")
            .font(.caption)
            .foregroundStyle(Color.ds.muted)
            .padding(.top, DS.Space.s5)
    }

    private func topSlots(_ slots: [BusyHours.Slot]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(slots.enumerated()), id: \.offset) { index, slot in
                if index > 0 { CardRule() }
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s5) {
                    Text("\(index + 1)").foregroundStyle(Color.ds.muted)
                    Text(slot.when)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                    Spacer(minLength: DS.Space.s4)
                    Text("\(Text(slot.orders.formatted()).fontWeight(.semibold).foregroundStyle(Color.ds.ink)) \(slot.orders == 1 ? "pedido" : "pedidos")")
                        .foregroundStyle(Color.ds.muted)
                }
                .font(.subheadline)
                .monospacedDigit()
                .padding(DS.Space.s5)
                .accessibilityElement(children: .combine)
            }
        }
        .dsCardBackground()
    }

    private func grid(_ busy: BusyHours, timezone: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s5) {
            // VoiceOver hears the same numbers in each hour's row.
            tappedHour(busy).accessibilityHidden(true)
            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    ForEach(busy.days, id: \.dayOfWeek) { Text($0.label).fontWeight(.semibold) }
                }
                .accessibilityHidden(true)
                ForEach(busy.hours, id: \.self) { hour in
                    GridRow {
                        Text("\(hour) h")
                            .monospacedDigit()
                            .fixedSize()
                            .gridColumnAlignment(.trailing)
                            .accessibilityLabel(busy.spoken(hour: hour))
                        ForEach(busy.days, id: \.dayOfWeek) { day in
                            let here = TappedHour(day: day.dayOfWeek, hour: hour)
                            swatch(busy.tone(day: day.dayOfWeek, hour: hour))
                                .frame(height: 20)
                                .overlay { if tapped == here { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.ds.ink, lineWidth: 2) } }
                                .contentShape(Rectangle().inset(by: -1.5)) // no dead gap between hours
                                .onTapGesture { tapped = tapped == here ? nil : here }
                        }
                    }
                }
            }
            HStack(spacing: DS.Space.s2) {
                HStack(spacing: DS.Space.s2) {
                    Text("Menos")
                    ForEach(0..<BusyHours.toneCount, id: \.self) { swatch($0).frame(width: 14, height: 10) }
                    Text("Más")
                }
                .accessibilityHidden(true)
                Spacer(minLength: DS.Space.s4)
                Text(BusyHours.caption(timezone: timezone))
                    .multilineTextAlignment(.trailing)
            }
        }
        .font(.caption2)
        .foregroundStyle(Color.ds.muted)
        // Eight columns: larger labels wouldn't fit. The three busiest hours above do grow.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(DS.Space.s5)
        .dsCardBackground()
    }

    /// Above the grid, where the tab bar can't cover it, and always two lines tall so the grid doesn't move.
    private func tappedHour(_ busy: BusyHours) -> some View {
        let slot = tapped.map { busy.slot(day: $0.day, hour: $0.hour) }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(slot?.when ?? "Toca una hora")
                Spacer(minLength: DS.Space.s4)
                if let slot {
                    Text(slot.orders == 0 ? "Sin pedidos" : "\(slot.orders.formatted()) \(slot.orders == 1 ? "pedido" : "pedidos")").monospacedDigit()
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.ds.ink)
            Text(tapped.map { busy.share(day: $0.day, hour: $0.hour) ?? " " } ?? "Verás sus pedidos aquí.").font(.caption)
        }
    }

    private func swatch(_ tone: Int) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(tone == 0 ? Color.ds.line2 : Tone.info.color.opacity([0, 0.28, 0.5, 0.74, 1][tone]))
    }
}
