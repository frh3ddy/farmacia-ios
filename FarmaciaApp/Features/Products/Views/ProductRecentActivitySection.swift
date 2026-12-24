import SwiftUI
import FarmaciaKit

// MARK: - Product Recent Activity Section

struct ProductRecentActivitySection<Activity: View>: View {
    let locationName: String?
    let items: [ProductActivityItem]
    let isLoading: Bool
    /// Nothing yet, or what couldn't load.
    let message: String?
    /// Where "Ver toda la actividad" leads.
    @ViewBuilder let activity: () -> Activity

    var body: some View {
        recentActivitySection
    }

    /// Nothing happened yet → one 44pt row; otherwise the last 5 and "Ver toda la actividad".
    private var recentActivitySection: some View {
        let visible = Array(items.prefix(3))
        return VStack(alignment: .leading, spacing: DS.Spacing.m) {
            CardHeader(title: locationName.map { "Actividad · \($0)" } ?? "Actividad") {
                NavigationLink {
                    activity()
                } label: {
                    HStack(spacing: DS.Spacing.xxs) {
                        Text("Ver todo")
                        Image(systemName: "chevron.right")
                            .font(.caption)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ds.ink)
                    .frame(minHeight: DS.minTapSize)
                }
                .frame(height: DS.Spacing.l)
            }

            if let text = isLoading && visible.isEmpty ? "Cargando movimientos…" : message {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.muted)
            }

            ForEach(visible) { item in
                activityRow(item)
                if item.id != visible.last?.id {
                    Divider()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func activityRow(_ item: ProductActivityItem) -> some View {
        HStack(spacing: DS.Spacing.s) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(item.title)
                    .font(.subheadline.weight(.medium))
                Text([item.subtitle, DisplayDate.shortDay(item.date)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
            }

            Spacer()

            Text(item.quantityDisplay)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(item.quantityColor)
        }
        .accessibilityElement(children: .combine)
    }
}
