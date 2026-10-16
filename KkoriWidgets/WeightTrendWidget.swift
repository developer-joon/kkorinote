import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI
import WidgetKit

/// 체중 추세 위젯 (Pro, FR-HOM-06).
struct WeightTrendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeightTrend", provider: WeightProvider()) { entry in
            WeightTrendView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("체중 추세")
        .description("최근 체중과 변화를 보여줘요. (Pro)")
        .supportedFamilies([.systemSmall])
    }
}

struct WeightWidgetEntry: TimelineEntry {
    let date: Date
    let isPro: Bool
    let petName: String?
    let latest: String?
    let change: String?
}

struct WeightProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeightWidgetEntry {
        WeightWidgetEntry(date: Date(), isPro: true, petName: "콩이", latest: "3.42 kg", change: "+0.12 kg")
    }

    func getSnapshot(in context: Context, completion: @escaping (WeightWidgetEntry) -> Void) {
        Task { @MainActor in completion(load()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeightWidgetEntry>) -> Void) {
        Task { @MainActor in
            completion(Timeline(entries: [load()], policy: .after(Date().addingTimeInterval(6 * 3600))))
        }
    }

    @MainActor
    private func load() -> WeightWidgetEntry {
        guard SharedStore.isPro else { return WeightWidgetEntry(date: Date(), isPro: false, petName: nil, latest: nil, change: nil) }
        let context = SharedStore.controllerProvider().viewContext
        let pets = (try? context.fetch(PetRepository.visiblePetsRequest()))?.filter { $0.status == .active } ?? []
        guard let pet = pets.first(where: { $0.id == SharedStore.selectedPetID }) ?? pets.first, let petID = pet.id else {
            return WeightWidgetEntry(date: Date(), isPro: true, petName: nil, latest: nil, change: nil)
        }
        let range = DateInterval(start: Date().addingTimeInterval(-90 * 86_400), end: Date().addingTimeInterval(60))
        let entries = (try? context.fetch(EntryRepository.timelineRequest(petIDs: [petID], kinds: [.weight], range: range))) ?? []
        let points = entries.compactMap { entry -> WeightTrend.Point? in
            guard case .weight(let w) = entry.decodedPayload, let date = entry.occurredAt else { return nil }
            return WeightTrend.Point(date: date, kilograms: w.kilograms(), excluded: w.excludedFromChart)
        }
        let unit = SharedStore.weightUnit
        let latest = points.filter { !$0.excluded }.max { $0.date < $1.date }
        let change = WeightTrend.change(points).map { change -> String in
            let delta = WeightUnit.kg.convert(change.kilograms, to: unit)
            return "\(delta > 0 ? "+" : "")\(unit.format(delta))"
        }
        return WeightWidgetEntry(date: Date(), isPro: true, petName: pet.displayName,
                                 latest: latest.map { unit.format(WeightUnit.kg.convert($0.kilograms, to: unit)) }, change: change)
    }
}

struct WeightTrendView: View {
    let entry: WeightWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("체중", systemImage: "scalemass.fill").font(.caption.weight(.semibold))
            if !entry.isPro {
                Spacer()
                Text("꼬리노트 Pro에서 쓸 수 있는 위젯이에요.").font(.footnote)
                Spacer()
            } else if let latest = entry.latest {
                Text(entry.petName ?? "").font(.caption).foregroundStyle(.secondary).privacySensitive()
                Text(latest).font(.title2.bold()).monospacedDigit()
                if let change = entry.change {
                    Text(String(localized: "90일 \(change)")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            } else {
                Spacer()
                Text("체중 기록이 없어요").font(.footnote).foregroundStyle(.secondary)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
