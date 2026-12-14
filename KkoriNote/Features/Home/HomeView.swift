import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 홈 (S-10): 반려동물 선택기, 빠른 기록, 다가오는 일정, 최근 기록.
struct HomeView: View {
    @Environment(AppEnvironment.self) private var env
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>
    @State private var addingPet = false

    var body: some View {
        NavigationStack {
            Group {
                if pets.isEmpty {
                    EmptyStateView(
                        title: "반려동물을 추가해 주세요",
                        message: "반려동물을 등록하면 식사, 산책, 투약을 바로 기록할 수 있어요.",
                        actionTitle: "반려동물 추가") { addingPet = true }
                } else if let heroPet {
                    // 한 마리를 고른 상태: 큰 사진 헤더, 내비게이션 막대는 숨긴다.
                    ScrollView {
                        VStack(alignment: .leading, spacing: Spacing.xl) {
                            PetHeroHeader(pet: heroPet) { addingPet = true }
                            if pets.count > 1 { PetSwitcher() }
                            sections.padding(.horizontal, Spacing.l)
                        }
                        .padding(.bottom, Spacing.xxl)
                    }
                    .ignoresSafeArea(edges: .top)
                } else {
                    ScrollView {
                        sections
                            .padding(.horizontal, Spacing.l)
                            .padding(.bottom, Spacing.xxl)
                    }
                    .safeAreaInset(edge: .top) { PetSwitcher().padding(.vertical, Spacing.s).background(.bar, ignoresSafeAreaEdges: []) }
                }
            }
            .background(Color.screenBackground)
            .navigationTitle("꼬리노트")
            .toolbar(heroPet == nil ? .automatic : .hidden, for: .navigationBar)
            .navigationDestination(for: CDEntry.self) { EntryDetailView(entry: $0) }
            .sheet(isPresented: $addingPet) { PetEditorView(pet: nil) }
        }
    }

    /// 고른 반려동물, 또는 한 마리뿐이면 그 반려동물. "전체"면 nil(헤더 없음).
    private var heroPet: CDPet? {
        if let id = env.settings.selectedPetID { return pets.first { $0.id == id } }
        return pets.count == 1 ? pets.first : nil
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            TodaySection(petID: env.settings.selectedPetID)
            QuickLogBar(pets: Array(pets))
            UpcomingSection(petID: env.settings.selectedPetID)
            RecentEntriesSection(petID: env.settings.selectedPetID)
        }
    }
}

struct RecentEntriesSection: View {
    @Environment(AppEnvironment.self) private var env
    @FetchRequest private var entries: FetchedResults<CDEntry>
    private let showsPet: Bool

    init(petID: UUID?) {
        let request = EntryRepository.timelineRequest(petIDs: petID.map { [$0] })
        request.fetchLimit = 5
        _entries = FetchRequest(fetchRequest: request)
        showsPet = petID == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("최근 기록").font(.title3.bold())
            if entries.isEmpty {
                Text("아직 기록이 없어요. 위의 빠른 기록 버튼을 눌러 보세요.")
                    .font(.subheadline).foregroundStyle(.secondary).card()
            } else {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        NavigationLink(value: entry) {
                            EntryRow(entry: entry, showsPet: showsPet).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, Spacing.xs)
                        if entry != entries.last { Divider() }
                    }
                }
                .card()
            }
        }
    }
}

/// 다가오는 일정: 접종 예정일, 병원 예약, 자유 일정을 날짜순으로 3개.
struct UpcomingSection: View {
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env
    @FetchRequest private var vaccinations: FetchedResults<CDEntry>
    @FetchRequest private var appointments: FetchedResults<CDAppointment>
    @FetchRequest private var reminders: FetchedResults<CDReminder>

    init(petID: UUID?) {
        self.petID = petID
        let ids = petID.map { [$0] }
        _vaccinations = FetchRequest(fetchRequest: EntryRepository.timelineRequest(petIDs: ids, kinds: [.vaccination]))
        _appointments = FetchRequest(fetchRequest: AppointmentRepository.scheduledRequest(petIDs: ids))
        _reminders = FetchRequest(fetchRequest: ReminderRepository.openRequest(petIDs: ids))
    }

    private struct Item: Identifiable {
        let id: NSManagedObjectID
        let symbol: String
        let title: String
        let date: Date
    }

    private var items: [Item] {
        let vaccines = VaccinationSchedule.upcoming(Array(vaccinations), limit: 3).map {
            Item(id: $0.entry.objectID, symbol: "syringe.fill", title: "\($0.entry.pet?.displayName ?? "") · \($0.name)", date: $0.dueDate)
        }
        let visits = appointments.filter { $0.pet?.status == .active }.prefix(3).compactMap { a -> Item? in
            a.scheduledAt.map { Item(id: a.objectID, symbol: "cross.case.fill", title: "\(a.pet?.displayName ?? "") · \(a.title ?? a.type.title)", date: $0) }
        }
        let others = reminders.filter { $0.pet?.status == .active }.prefix(3).compactMap { r -> Item? in
            r.fireAt.map { Item(id: r.objectID, symbol: "bell.fill", title: "\(r.pet?.displayName ?? "") · \(r.title ?? "")", date: $0) }
        }
        return Array((vaccines + visits + others).sorted { $0.date < $1.date }.prefix(3))
    }

    var body: some View {
        let items = items
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("다가오는 일정").font(.title3.bold())
                VStack(alignment: .leading, spacing: Spacing.m) {
                    ForEach(items) { item in
                        HStack {
                            Image(systemName: item.symbol).foregroundStyle(.tint).frame(width: 24).accessibilityHidden(true)
                            VStack(alignment: .leading) {
                                Text(item.title).font(.subheadline.weight(.semibold))
                                Text(item.date, format: .dateTime.month().day().weekday().hour().minute()).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            DueStatusLabel(dueDate: item.date)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card()
            }
        }
    }
}

/// 예정 / 임박(7일 이내) / 기한 초과 (FR-VET-04).
struct DueStatusLabel: View {
    let dueDate: Date
    var now = Date()

    var body: some View {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: dueDate)).day ?? 0
        if days < 0 {
            StatusLabel(text: "기한 지남", systemImage: "exclamationmark.triangle.fill", tone: .danger)
        } else if days <= 7 {
            StatusLabel(text: "\(days)일 남음", systemImage: "clock.fill", tone: .warning)
        } else {
            StatusLabel(text: "예정", systemImage: "calendar", tone: .neutral)
        }
    }
}

/// 같은 반려동물·같은 접종 이름의 가장 최근 기록만 다음 예정일을 가진다고 본다.
enum VaccinationSchedule {
    struct Item {
        let entry: CDEntry
        let name: String
        let dueDate: Date
    }

    static func upcoming(_ entries: [CDEntry], limit: Int) -> [Item] {
        var latest: [String: CDEntry] = [:]
        for entry in entries {
            guard case .vaccination(let v) = entry.decodedPayload, let petID = entry.pet?.id,
                  entry.pet?.status == .active else { continue }
            let key = "\(petID)|\(v.name.lowercased())"
            if let current = latest[key], (current.occurredAt ?? .distantPast) >= (entry.occurredAt ?? .distantPast) { continue }
            latest[key] = entry
        }
        return latest.values.compactMap { entry -> Item? in
            guard case .vaccination(let v) = entry.decodedPayload, let due = v.nextDue else { return nil }
            return Item(entry: entry, name: v.name, dueDate: due.startOfDay(in: .current))
        }
        .sorted { $0.dueDate < $1.dueDate }
        .prefix(limit)
        .map { $0 }
    }
}
