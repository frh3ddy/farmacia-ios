import SwiftUI
import FarmaciaKit

/// The Nómina board's control for Inicio and Resultados. Always there, so a period that fails to load can be changed.
struct PeriodStrip: View {
    @Binding var period: DashboardPeriod

    var body: some View {
        VStack(spacing: DS.Space.s1) {
            Picker("Periodo", selection: Binding(get: { period.grain }, set: { period = $0.current })) {
                ForEach(DashboardPeriod.Grain.allCases, id: \.self) { Text($0.name) }
            }
            .pickerStyle(.segmented)
            HStack {
                arrow("chevron.left", "Periodo anterior", to: period.previous)
                VStack(spacing: 1) {
                    Text(period.displayName)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.ds.ink)
                    Text(PeriodLabel(period).text)
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                arrow("chevron.right", "Periodo siguiente", to: period.next)
            }
        }
        .padding(.top, DS.Space.s5)
        .padding(.bottom, DS.Space.s2)
    }

    private func arrow(_ symbol: String, _ label: String, to target: DashboardPeriod?) -> some View {
        Button { if let target { period = target } } label: {
            Image(systemName: symbol)
                .fontWeight(.semibold)
                .frame(width: DS.minTapSize, height: DS.minTapSize)
                .contentShape(.rect)
        }
        .foregroundStyle(target == nil ? Color.ds.faint : Color.ds.ink)
        .disabled(target == nil)
        .accessibilityLabel(label)
    }
}
