import SwiftUI
import FarmaciaKit

/// The app's main features with sample data, before this phone is activated. Opens once by itself, and again from
/// "Ver cómo funciona" on the activation screen.
struct AppTourView: View {
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pages = AppTour.pages()
    @State private var current = 0

    private var isLast: Bool { current >= pages.count - 1 }

    var body: some View {
        TabView(selection: $current) {
            ForEach(pages.indices, id: \.self) { page(pages[$0]).tag($0) }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(Color.ds.paper)
        .safeAreaInset(edge: .bottom) { actions }
    }

    private func page(_ page: AppTour.Page) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(page.title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color.ds.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(page.lead)
                    .font(.subheadline)
                    .foregroundStyle(Color.ds.muted)
                    .padding(.top, DS.Space.s3)

                SectionHeader(page.cardTitle).padding(.top, DS.Space.s6)
                VStack(spacing: 0) {
                    ForEach(page.rows, id: \.title) { row in
                        if row != page.rows.first { CardRule() }
                        DSRow(title: row.title, subtitle: row.detail) {
                            VStack(alignment: .trailing, spacing: 2) {
                                if let value = row.value {
                                    Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.ds.ink)
                                }
                                if let badge = row.badge { ToneBadge(badge, tone: row.tone) }
                            }
                        }
                        .padding(.vertical, DS.Space.s2)
                        .accessibilityElement(children: .combine)
                    }
                }
                .dsCardBackground()
                Text("Datos de ejemplo")
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, DS.Space.s5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Space.s6)
            .padding(.vertical, DS.Space.s7)
        }
    }

    private var actions: some View {
        VStack(spacing: DS.Space.s3) {
            HStack(spacing: DS.Space.s3) {
                ForEach(pages.indices, id: \.self) { index in
                    Circle().fill(index == current ? Color.ds.ink : Color.ds.line).frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Página \(current + 1) de \(pages.count)")
            .padding(.bottom, DS.Space.s3)
            Button {
                if isLast { onDone() } else { withAnimation(reduceMotion ? nil : .default) { current += 1 } }
            } label: {
                CapsuleLabel(isLast ? "Activar este teléfono" : "Siguiente")
            }
            // Kept in place on the last page, so the button above doesn't move under the finger.
            Button("Saltar", action: onDone)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ds.ink2)
                .frame(minHeight: DS.minTapSize)
                .opacity(isLast ? 0 : 1)
                .disabled(isLast)
                .accessibilityHidden(isLast)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DS.Space.s6)
        .padding(.vertical, DS.Space.s4)
        .background(Color.ds.paper)
    }
}

#Preview { AppTourView {} }
