import SwiftUI
import FarmaciaKit

// MARK: - Products Search Bar
//
// The board's search field: magnifier, text, a clear button, a hairline and the filter icon with the count of
// filters on. Under it, one dark pill per active filter, each with its ×.

struct ProductsSearchBar: View {
    @Binding var text: String
    var prompt = "Nombre, sustancia, código o últimos dígitos"
    var activeFilters = 0
    var focus: FocusState<Bool>.Binding
    /// Nil: no filter icon.
    var onFilters: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: DS.Space.s4) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.ds.muted)
            // iOS shrinks a hint that doesn't fit: with very large text, a short one stays readable.
            TextField(typeSize.isAccessibilitySize ? "Buscar" : prompt, text: $text)
                .accessibilityLabel(prompt)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(focus)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.ds.faint)
                }
                .buttonStyle(.plain) // in a List row, an unstyled Button fires with its neighbours
                .accessibilityLabel("Borrar búsqueda")
            }
            if let onFilters {
                Rectangle().fill(Color.ds.line).frame(width: DS.hairline, height: 22)
                Button(action: onFilters) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ds.ink)
                        .overlay(alignment: .topTrailing) {
                            if activeFilters > 0 {
                                Text("\(activeFilters)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Color.ds.ink)
                                    .offset(x: 9, y: -9)
                            }
                        }
                        .frame(minWidth: DS.minTapSize, minHeight: DS.minTapSize)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(activeFilters > 0 ? "Filtros, \(activeFilters) activos" : "Filtros")
            }
        }
        .padding(.leading, DS.Space.s5)
        .padding(.trailing, DS.Space.s2)
        .frame(minHeight: DS.minTapSize + 4)
        .dsCardBackground(radius: DS.Radius.card)
    }
}

/// A dark pill with a dot, a name and ×: how an active state or facet shows under the search.
struct ActiveFilterPill: View {
    let title: String
    var showsDot = true
    let onRemove: () -> Void

    var body: some View {
        Button(action: onRemove) {
            HStack(spacing: DS.Space.s3) {
                if showsDot { Circle().fill(Color.ds.card).frame(width: 7, height: 7) }
                Text(title).font(.subheadline.weight(.semibold))
                Image(systemName: "xmark").font(.caption.weight(.bold))
            }
            .foregroundStyle(Color.ds.card)
            .padding(.horizontal, DS.Space.s5)
            .frame(minHeight: DS.minTapSize)
            .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.chip))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), quitar filtro")
    }
}
