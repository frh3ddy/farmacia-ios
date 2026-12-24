import SwiftUI
import FarmaciaKit

// MARK: - Filtros sheet (Productos board)
//
// "Estado en <tienda>" as a radio list with counts, then Categoría (and its subcategorías once one is picked) and
// Proveedor (owner / manager). Changes stay in a draft until "Ver N productos"; Limpiar empties the draft. The counts
// come from GET /products/facets and honor the other picks. Attributes (forma, medida…) aren't here yet.

struct ProductFiltersSheet: View {
    let storeName: String
    let states: [ProductFilter]
    /// The server's count for a state (nil while unknown).
    let stateCount: (ProductFilter) -> Int?
    let locationId: String?
    let search: String
    @Binding var filter: ProductFilter?
    @Binding var facetSelection: FacetSelection
    @Environment(\.dismiss) private var dismiss

    @StateObject private var model = ProductFacetsModel()
    @State private var draftFilter: ProductFilter?
    @State private var draftFacets = FacetSelection()

    private var resultCount: Int? {
        model.facets.map { $0.resultCount(draftFacets) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s6) {
                    stateSection
                    categorySection
                    attributeSections
                    supplierSection
                }
                .padding(.horizontal, DS.Space.gutterList)
                .padding(.bottom, DS.Space.s7)
            }
            .background(Color.ds.paper)
            .navigationTitle("Filtros")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Limpiar") { draftFilter = nil; draftFacets = FacetSelection() }
                        .disabled(draftFilter == nil && draftFacets.isEmpty)
                }
            }
            .safeAreaInset(edge: .bottom) { applyBar }
        }
        .onAppear { draftFilter = filter; draftFacets = facetSelection }
        .task(id: draftKey) {
            await model.load(locationId: locationId, search: search, filter: draftFilter, selection: draftFacets)
        }
    }

    private struct DraftKey: Hashable { let filter: ProductFilter?; let facets: FacetSelection }
    private var draftKey: DraftKey { DraftKey(filter: draftFilter, facets: draftFacets) }

    // MARK: Sections

    private var stateSection: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            CapLabel("Estado en \(storeName)")
            VStack(spacing: 0) {
                ForEach(Array(states.enumerated()), id: \.element) { index, state in
                    if index > 0 { Divider().overlay(Color.ds.line2) }
                    optionRow(title: state.boardTitle, dot: state.dotTone, count: stateCount(state),
                              selected: draftFilter == state) {
                        draftFilter = draftFilter == state ? nil : state
                    }
                }
            }
            .dsCardBackground()
            Text("Para actuar (qué pedir, qué vence, qué pausar) usa Alertas.")
                .font(.footnote)
                .foregroundStyle(Color.ds.muted)
        }
    }

    @ViewBuilder
    private var categorySection: some View {
        if let categories = model.facets?.categories, !categories.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                CapLabel("Categoría")
                VStack(spacing: 0) {
                    ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                        if index > 0 { Divider().overlay(Color.ds.line2) }
                        optionRow(title: category.name, dot: nil, count: category.count,
                                  selected: draftFacets.categoryId == category.id) {
                            draftFacets.selectCategory(draftFacets.categoryId == category.id ? nil : category.id)
                        }
                    }
                }
                .dsCardBackground()
                subcategories(of: categories.first { $0.id == draftFacets.categoryId })
            }
        }
    }

    @ViewBuilder
    private func subcategories(of category: ProductFacets.Category?) -> some View {
        if let category, !category.subcategories.isEmpty {
            CapLabel("Subcategoría").padding(.top, DS.Space.s3)
            VStack(spacing: 0) {
                ForEach(Array(category.subcategories.enumerated()), id: \.element.id) { index, sub in
                    if index > 0 { Divider().overlay(Color.ds.line2) }
                    optionRow(title: sub.name, dot: nil, count: sub.count, selected: draftFacets.subcategoryId == sub.id) {
                        draftFacets.subcategoryId = draftFacets.subcategoryId == sub.id ? nil : sub.id
                    }
                }
            }
            .dsCardBackground()
        } else {
            Text("Elige una categoría para filtrar por sus atributos (forma, medida, color…).")
                .font(.footnote)
                .foregroundStyle(Color.ds.muted)
        }
    }

    /// One chip row per attribute key (forma, medida…) the current list has, with the value's count.
    @ViewBuilder
    private var attributeSections: some View {
        ForEach(model.facets?.attributes ?? [], id: \.key) { attribute in
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                CapLabel(attribute.key)
                FlowLayout(spacing: DS.Space.s3) {
                    ForEach(attribute.values, id: \.value) { item in
                        let on = draftFacets.hasAttribute(key: attribute.key, value: item.value)
                        Button {
                            draftFacets.toggleAttribute(key: attribute.key, value: item.value)
                        } label: {
                            Text("\(item.value) \(item.count)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(on ? Color.ds.card : Color.ds.ink)
                                .padding(.horizontal, DS.Space.s5)
                                .frame(minHeight: DS.minTapSize)
                                .background(on ? Color.ds.ink : Color.ds.card, in: .rect(cornerRadius: DS.Radius.chip))
                                .overlay { RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(Color.ds.line, lineWidth: DS.hairline) }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var supplierSection: some View {
        if let suppliers = model.facets?.suppliers, !suppliers.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                CapLabel("Proveedor")
                FlowLayout(spacing: DS.Space.s3) {
                    ForEach(suppliers) { supplier in
                        let on = draftFacets.supplierId == supplier.id
                        Button {
                            draftFacets.supplierId = on ? nil : supplier.id
                        } label: {
                            Text(supplier.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(on ? Color.ds.card : Color.ds.ink)
                                .padding(.horizontal, DS.Space.s5)
                                .frame(minHeight: DS.minTapSize)
                                .background(on ? Color.ds.ink : Color.ds.card, in: .rect(cornerRadius: DS.Radius.chip))
                                .overlay { RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(Color.ds.line, lineWidth: DS.hairline) }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: Pieces

    private func optionRow(title: String, dot: Tone?, count: Int?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Space.s5) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Color.ds.sel : Color.ds.line)
                if let dot {
                    Circle().fill(dot == .neutral ? Color.ds.faint : dot.color).frame(width: 8, height: 8)
                }
                Text(title).foregroundStyle(Color.ds.ink)
                Spacer()
                if let count {
                    Text("\(count)").font(.subheadline.monospacedDigit()).foregroundStyle(Color.ds.muted)
                }
            }
            .padding(.horizontal, DS.Space.s5)
            .frame(minHeight: DS.minTapSize + 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var applyBar: some View {
        Button {
            filter = draftFilter
            facetSelection = draftFacets
            dismiss()
        } label: {
            Text(resultCount.map { "Ver \($0) producto\($0 == 1 ? "" : "s")" } ?? "Ver productos")
                .font(.headline)
                .foregroundStyle(Color.ds.card)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Color.ds.ink, in: .rect(cornerRadius: DS.Radius.card))
        }
        .padding(.horizontal, DS.Space.gutterList)
        .padding(.vertical, DS.Space.s4)
        .background(Color.ds.paper)
    }
}
