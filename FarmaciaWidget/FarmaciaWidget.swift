import SwiftUI
import WidgetKit
import FarmaciaKit

// Board Widget: Por pagar on the home screen (small, medium) and the lock screen (rectangular, circular).
// `DueWidget` in FarmaciaKit decides everything it says.

@main
struct FarmaciaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PorPagar", provider: DueProvider()) { DueWidgetView(reading: $0.reading) }
            .configurationDisplayName("Por pagar")
            .description("Lo que vence en los próximos 7 días.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

struct DueEntry: TimelineEntry {
    let date: Date
    /// Nil: nobody who may see the bills has signed in.
    let reading: DueWidget.Reading?
}

struct DueProvider: TimelineProvider {
    func placeholder(in context: Context) -> DueEntry { entry(.now) }

    func getSnapshot(in context: Context, completion: @escaping (DueEntry) -> Void) { completion(entry(.now)) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DueEntry>) -> Void) {
        completion(Timeline(entries: DueWidget.moments(from: .now).map(entry), policy: .atEnd))
    }

    private func entry(_ date: Date) -> DueEntry {
        DueEntry(date: date, reading: DueWidgetStore.data?.reading(storeId: DueWidgetStore.storeId, showsLockAmounts: DueWidgetStore.showsLockAmounts, now: date))
    }
}

struct DueWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let reading: DueWidget.Reading?

    var body: some View {
        Group {
            if let reading {
                switch family {
                case .accessoryRectangular: rectangular(reading)
                case .accessoryCircular: circular(reading)
                case .systemMedium: medium(reading)
                default: small(reading)
                }
            } else {
                signedOut
            }
        }
        .widgetURL(URL(string: "farmacia://gastos"))
        .containerBackground(for: .widget) { Color.ds.card }
    }

    // MARK: Home screen

    private func small(_ reading: DueWidget.Reading) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                cap("Por pagar")
                Spacer(minLength: DS.Space.s1)
                Text(reading.store).font(.caption2.weight(.semibold)).foregroundStyle(Color.ds.muted)
            }
            Text(reading.count.formatted()).font(.largeTitle.weight(.medium)).monospacedDigit().foregroundStyle(Color.ds.ink)
            Text("en los próximos 7 días").font(.caption2.weight(.semibold)).foregroundStyle(Color.ds.muted)
            Spacer(minLength: 0)
            Text(reading.first)
                .font(.caption.weight(.semibold))
                .foregroundStyle(reading.firstTone == .critical ? Tone.critical.color : Color.ds.ink)
                .lineLimit(2)
            age(reading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }

    private func medium(_ reading: DueWidget.Reading) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            HStack {
                cap("Por pagar · \(reading.store)")
                Spacer(minLength: DS.Space.s3)
                Text(reading.total).font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(Color.ds.ink).privacySensitive()
            }
            if reading.rows.isEmpty { Text(reading.first).font(.footnote.weight(.semibold)).foregroundStyle(Color.ds.ink) }
            ForEach(reading.rows) { row in
                HStack(spacing: DS.Space.s3) {
                    Circle().fill(row.tone == .neutral ? Color.ds.line : row.tone.color).frame(width: 7, height: 7).accessibilityHidden(true)
                    Text(row.name).font(.footnote.weight(.semibold)).foregroundStyle(Color.ds.ink)
                    Spacer(minLength: 0)
                    Text(row.when).font(.caption2.weight(.semibold)).foregroundStyle(row.tone.color).layoutPriority(1)
                    if !row.amount.isEmpty {
                        Text(row.amount).font(.caption).monospacedDigit().foregroundStyle(Color.ds.ink2).layoutPriority(1).privacySensitive()
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            age(reading)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func cap(_ text: String) -> some View {
        Text(text).font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(Color.ds.muted).lineLimit(1)
    }

    private func age(_ reading: DueWidget.Reading) -> some View {
        Text(reading.age)
            .font(.caption2.weight(reading.isStale ? .semibold : .regular))
            .foregroundStyle(reading.isStale ? Tone.caution.color : Color.ds.muted)
    }

    // MARK: Lock screen

    private func rectangular(_ reading: DueWidget.Reading) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Por pagar · \(reading.store)").font(.caption2.weight(.bold))
            ForEach(Array(reading.lockLines.enumerated()), id: \.offset) { Text($1).font(.footnote.weight(.semibold)) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func circular(_ reading: DueWidget.Reading) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(reading.count.formatted()).font(.title2.weight(.semibold)).monospacedDigit()
                Text("por pagar").font(.caption2).minimumScaleFactor(0.6).lineLimit(1)
            }
            .padding(DS.Space.s1)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Nobody signed in

    @ViewBuilder private var signedOut: some View {
        if family == .accessoryCircular {
            Image(systemName: "creditcard").accessibilityLabel("Por pagar: entra a la app")
        } else {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                cap("Por pagar")
                Text("Entra a la app para ver aquí lo que vence.").font(.footnote.weight(.semibold))
            }
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
