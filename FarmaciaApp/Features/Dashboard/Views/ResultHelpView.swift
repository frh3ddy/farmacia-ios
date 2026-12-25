import SwiftUI
import FarmaciaKit

/// "¿Cómo funciona?" for "Lo que deja {sucursal}", with this month's own figures.
struct ResultHelpView: View {
    let storeName: String
    let through: String
    let result: StoreMonthResult
    @Environment(\.dismiss) private var dismiss

    private let points = [
        "Ventas menos lo que costó cada pieza vendida. Cada pieza cuesta lo que pagaste en su recepción, empezando por la más antigua. Eso es la ganancia en mercancía.",
        "Se suman las comisiones de Yastás. Se restan la merma y los gastos de la sucursal.",
        "Un recibo que cubre varios meses, como la luz cada 2 meses, se reparte entre esos meses. Los gastos generales del negocio no se restan aquí: se restan en Ganancia del negocio.",
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s5) {
                    ForEach(points.indices, id: \.self) { index in
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
                            Text("\(index + 1)")
                                .fontWeight(.semibold)
                                .foregroundStyle(Color.ds.muted)
                            Text(points[index]).foregroundStyle(Color.ds.ink2)
                        }
                        .font(.subheadline)
                    }
                    SectionHeader(through)
                    VStack(spacing: 0) {
                        // From the profit on goods down: sales are already inside it.
                        ForEach(result.rows.dropFirst(), id: \.label) { row in
                            ResultRow(row: row)
                            CardRule().padding(.horizontal, DS.Space.s5)
                        }
                        if let leaves = result.leaves {
                            ResultRow(row: .init(label: "Lo que deja \(storeName)", amount: leaves.text, tone: leaves.tone))
                        }
                    }
                    .dsCardBackground()
                    Text("Lo que falta por pagar todavía no se resta.")
                        .font(.caption)
                        .foregroundStyle(Color.ds.muted)
                }
                .padding(DS.Space.s6)
            }
            .background(Color.ds.paper)
            .navigationTitle("Lo que deja \(storeName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
