import SwiftUI
import FarmaciaKit

/// The dates of Resultados and Recepciones: a period, or "Otras fechas".
struct ReportDatesBar: View {
    @Binding var period: DashboardPeriod
    /// "Otras fechas"; nil: the period.
    @Binding var dates: ClosedRange<Date>?

    var body: some View {
        if let dates {
            VStack(spacing: DS.Space.s3) {
                DatePicker("Desde", selection: Binding(get: { dates.lowerBound }, set: { self.dates = $0...max($0, dates.upperBound) }),
                           in: ...Date(), displayedComponents: .date)
                DatePicker("Hasta", selection: Binding(get: { dates.upperBound }, set: { self.dates = min($0, dates.lowerBound)...$0 }),
                           in: ...Date(), displayedComponents: .date)
            }
            .font(.subheadline)
            .padding(DS.Space.s5)
            .dsCardBackground()
            .padding(.top, DS.Space.s5)
            datesButton("Volver a día, semana, mes y año", systemImage: "arrow.uturn.backward") { self.dates = nil }
        } else {
            PeriodStrip(period: $period)
            datesButton("Otras fechas", systemImage: "calendar") {
                let (first, last) = period.dates()
                dates = first...last
            }
        }
    }

    private func datesButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(Tone.info.color)
            .frame(maxWidth: .infinity, minHeight: DS.minTapSize)
    }
}
