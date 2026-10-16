import AppIntents
import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI
import WidgetKit

/// 오늘의 투약 위젯 (FR-HOM-02~04). 잠금 화면에서는 약 이름·반려동물 이름을 가린다.
struct TodayDosesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayDoses", provider: DoseProvider()) { entry in
            TodayDosesView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("오늘의 투약")
        .description("다음 투약과 오늘 할 일을 보여주고 바로 완료할 수 있어요.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct DoseWidgetItem: Identifiable, Hashable {
    let id: UUID
    let medicationID: UUID
    let scheduleID: UUID
    let scheduledAt: Date
    let petName: String
    let medicationName: String
    let done: Bool
}

struct DoseWidgetEntry: TimelineEntry {
    let date: Date
    let items: [DoseWidgetItem]
    let showMedicationNames: Bool
}

struct DoseProvider: TimelineProvider {
    func placeholder(in context: Context) -> DoseWidgetEntry {
        DoseWidgetEntry(date: Date(), items: [
            DoseWidgetItem(id: UUID(), medicationID: UUID(), scheduleID: UUID(), scheduledAt: Date(), petName: "콩이", medicationName: "약", done: false),
        ], showMedicationNames: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (DoseWidgetEntry) -> Void) {
        Task { @MainActor in completion(load(now: Date())) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DoseWidgetEntry>) -> Void) {
        Task { @MainActor in
            let now = Date()
            let entry = load(now: now)
            let nextDose = entry.items.first { !$0.done && $0.scheduledAt > now }?.scheduledAt
            let refresh = min(nextDose ?? .distantFuture, now.addingTimeInterval(30 * 60), Calendar.current.startOfDay(for: now).addingTimeInterval(86_400))
            completion(Timeline(entries: [entry], policy: .after(refresh)))
        }
    }

    @MainActor
    private func load(now: Date) -> DoseWidgetEntry {
        let context = SharedStore.controllerProvider().viewContext
        let petIDs = SharedStore.selectedPetID.map { [$0] }
        let entries = (try? DoseAgenda(context: context).entries(petIDs: petIDs, in: DoseAgenda.today(now: now), now: now)) ?? []
        let items = entries.compactMap { entry -> DoseWidgetItem? in
            guard let medicationID = entry.medication.id else { return nil }
            return DoseWidgetItem(
                id: entry.item.eventID, medicationID: medicationID, scheduleID: entry.item.scheduleID,
                scheduledAt: entry.item.scheduledAt, petName: entry.pet?.displayName ?? "",
                medicationName: entry.medication.name ?? "", done: entry.item.state == .done || entry.item.state == .skipped)
        }
        return DoseWidgetEntry(date: now, items: items, showMedicationNames: SharedStore.showMedicationNames)
    }
}

struct TodayDosesView: View {
    let entry: DoseWidgetEntry
    @Environment(\.widgetFamily) private var family

    private var pending: [DoseWidgetItem] { entry.items.filter { !$0.done } }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let next = pending.first {
                Text("투약 \(next.scheduledAt.formatted(date: .omitted, time: .shortened))")
            } else {
                Text("오늘 투약 완료")
            }
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text("다음 투약").font(.headline)
                if let next = pending.first {
                    Text(next.scheduledAt, style: .time)
                    Text(next.petName).privacySensitive()
                } else {
                    Text("오늘은 모두 완료")
                }
            }
        case .systemMedium:
            VStack(alignment: .leading, spacing: 6) {
                header
                if entry.items.isEmpty {
                    Text("오늘 예정된 투약이 없어요").font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(Array(pending.prefix(3))) { row($0) }
                if pending.isEmpty, !entry.items.isEmpty {
                    Label("오늘 투약을 모두 마쳤어요", systemImage: "checkmark.circle.fill").font(.footnote)
                }
                Spacer(minLength: 0)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                header
                if let next = pending.first {
                    Text(next.scheduledAt, style: .time).font(.title2.bold())
                    Text(title(for: next)).font(.footnote).lineLimit(2).privacySensitive()
                    Spacer(minLength: 0)
                    Button(intent: CompleteDoseIntent(medicationID: next.medicationID, scheduleID: next.scheduleID, scheduledAt: next.scheduledAt)) {
                        Label("완료", systemImage: "checkmark").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Spacer()
                    Label(entry.items.isEmpty ? "예정 없음" : "모두 완료", systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                    Spacer()
                }
            }
        }
    }

    private var header: some View {
        let done = entry.items.filter(\.done).count
        return HStack {
            Label("투약", systemImage: "pills.fill").font(.caption.weight(.semibold))
            Spacer()
            Text("\(done)/\(entry.items.count)").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func title(for item: DoseWidgetItem) -> String {
        entry.showMedicationNames ? "\(item.petName) · \(item.medicationName)" : item.petName
    }

    private func row(_ item: DoseWidgetItem) -> some View {
        HStack {
            Button(intent: CompleteDoseIntent(medicationID: item.medicationID, scheduleID: item.scheduleID, scheduledAt: item.scheduledAt)) {
                Image(systemName: "circle").font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("투약 완료")
            Text(item.scheduledAt, style: .time).font(.subheadline.monospacedDigit())
            Text(title(for: item)).font(.subheadline).lineLimit(1).privacySensitive()
        }
    }
}
