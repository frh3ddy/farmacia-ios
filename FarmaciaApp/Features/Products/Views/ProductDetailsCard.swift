import SwiftUI
import FarmaciaKit

// MARK: - Product Details Card

struct ProductDetailsCard: View {
    let product: Product
    let role: StaffRole?

    var body: some View {
        detailsCard
    }

    private var detailsCard: some View {
        TitledCard(title: "Detalles") {} content: {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                // The Square description only when it says something the name doesn't.
                if let description = ProductDescription.shown(product.squareDescription, name: product.displayName, role: role) {
                    detailRow(title: "Descripción", value: description)
                    Divider()
                }

                if let category = product.category {
                    detailRow(title: "Categoría", value: category.name)
                    Divider()
                }

                if product.rowTags != nil {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("Nombre en ticket y Square")
                            .font(.subheadline)
                            .foregroundStyle(Color.ds.muted)
                        Text(product.displayName)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Divider()
                }

                if let createdAt = product.createdAt {
                    detailRow(title: "Creado", value: DisplayDate.day(createdAt))
                    Divider()
                }

                squareSyncLine
            }
        }
    }

    private func detailRow(title: String, value: String) -> some View {
        LabeledContent {
            Text(value)
                .multilineTextAlignment(.trailing)
        } label: {
            Text(title)
                .foregroundStyle(Color.ds.muted)
        }
        .font(.subheadline)
    }

    /// "Square POS sincronizado hace 2 días" — words + glyph, not a dot alone.
    private var squareSyncLine: some View {
        let synced = product.hasSquareSync == true
        let tone: Tone = synced ? .positive : .caution
        let detail = synced
            ? product.squareDataSyncedAt.map { "Sincronizado · \(DisplayDate.relative($0))" } ?? "Sincronizado"
            : "Solo local, no visible"
        return LabeledContent {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: synced ? "circle.fill" : "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(tone.color)
                Text(detail)
                    .foregroundStyle(Color.ds.ink)
            }
        } label: {
            Text("Square")
                .foregroundStyle(Color.ds.muted)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
