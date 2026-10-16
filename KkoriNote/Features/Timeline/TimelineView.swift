import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 타임라인 탭 (S-20). 반려동물 선택기·검색·유형 필터.
struct TimelineScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var search = ""
    @State private var kinds: Set<EntryKind> = []
    @State private var tagIDs: Set<UUID> = []
    @State private var authors: Set<String> = []
    @State private var isAdding = false
    @State private var structuringPet: CDPet?
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>

    var body: some View {
        NavigationStack {
            TimelineList(petID: env.settings.selectedPetID, search: search, kinds: kinds, tagIDs: tagIDs, authors: authors)
                .navigationTitle("타임라인")
                .searchable(text: $search, prompt: "메모, 접종명, 진단 내용 검색")
                .safeAreaInset(edge: .top) { PetSwitcher().padding(.vertical, Spacing.s).background(.bar) }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        TimelineFilterMenu(kinds: $kinds, tagIDs: $tagIDs, authors: $authors, petID: env.settings.selectedPetID)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button("기록 추가", systemImage: "plus") { isAdding = true }
                            if env.ai.isConfigured, let pet = noteTarget {
                                Button("메모로 한 번에 기록 (AI)", systemImage: "sparkles") { structuringPet = pet }
                            }
                        } label: {
                            Label("기록 추가", systemImage: "plus")
                        } primaryAction: {
                            isAdding = true
                        }
                    }
                }
                .sheet(isPresented: $isAdding) {
                    EntryEditorView(mode: .create(petID: env.settings.selectedPetID, kind: nil))
                }
                .navigationDestination(for: CDEntry.self) { EntryDetailView(entry: $0) }
                .sheet(item: $structuringPet) { NoteStructuringView(pet: $0) }
        }
    }

    /// 메모 구조화 대상: 선택된(또는 유일한) 기록 가능한 반려동물.
    private var noteTarget: CDPet? {
        let writable = pets.filter { $0.status == .active && env.canWrite($0) }
        return writable.first { $0.id == env.settings.selectedPetID } ?? (writable.count == 1 ? writable.first : nil)
    }
}

/// 유형·태그·작성자 필터 (FR-RPT-01).
struct TimelineFilterMenu: View {
    @Binding var kinds: Set<EntryKind>
    @Binding var tagIDs: Set<UUID>
    @Binding var authors: Set<String>
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env
    @FetchRequest private var tags: FetchedResults<CDTag>

    init(kinds: Binding<Set<EntryKind>>, tagIDs: Binding<Set<UUID>>, authors: Binding<Set<String>>, petID: UUID?) {
        _kinds = kinds
        _tagIDs = tagIDs
        _authors = authors
        self.petID = petID
        _tags = FetchRequest(fetchRequest: TagRepository.tagsRequest(petIDs: petID.map { [$0] }))
    }

    private var isFiltering: Bool { !kinds.isEmpty || !tagIDs.isEmpty || !authors.isEmpty }

    var body: some View {
        Menu {
            Button("필터 해제") {
                kinds = []
                tagIDs = []
                authors = []
            }
            Menu("유형") {
                ForEach(EntryKind.allCases, id: \.self) { kind in
                    Toggle(kind.title, isOn: Binding(
                        get: { kinds.contains(kind) },
                        set: { if $0 { kinds.insert(kind) } else { kinds.remove(kind) } }))
                }
            }
            if !tags.isEmpty {
                Menu("태그") {
                    ForEach(tags) { tag in
                        if let id = tag.id {
                            Toggle(tag.name ?? "", isOn: Binding(
                                get: { tagIDs.contains(id) },
                                set: { if $0 { tagIDs.insert(id) } else { tagIDs.remove(id) } }))
                        }
                    }
                }
            }
            let names = (try? env.entries.authorNames()) ?? []
            if names.count > 1 {
                Menu("작성자") {
                    ForEach(names, id: \.self) { name in
                        Toggle(name, isOn: Binding(
                            get: { authors.contains(name) },
                            set: { if $0 { authors.insert(name) } else { authors.remove(name) } }))
                    }
                }
            }
        } label: {
            Label("필터", systemImage: isFiltering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }
}

/// 조건이 바뀔 때마다 FetchRequest를 새로 만든다. 날짜별 섹션은 Core Data가 나눠 주므로 기록이 많아도 가볍다 (NFR-02).
struct TimelineList: View {
    @Environment(AppEnvironment.self) private var env
    @SectionedFetchRequest private var sections: SectionedFetchResults<String, CDEntry>
    private let showsPet: Bool
    private let isFiltered: Bool

    init(petID: UUID?, search: String, kinds: Set<EntryKind>, tagIDs: Set<UUID> = [], authors: Set<String> = []) {
        _sections = SectionedFetchRequest(
            fetchRequest: EntryRepository.timelineRequest(
                petIDs: petID.map { [$0] }, kinds: kinds.isEmpty ? nil : Array(kinds), search: search,
                tagIDs: Array(tagIDs), authors: Array(authors)),
            sectionIdentifier: \.dayIdentifier)
        showsPet = petID == nil
        isFiltered = !search.isEmpty || !kinds.isEmpty || !tagIDs.isEmpty || !authors.isEmpty
    }

    var body: some View {
        List {
            ForEach(sections) { section in
                Section {
                    ForEach(section) { entry in
                        NavigationLink(value: entry) {
                            EntryRow(entry: entry, showsPet: showsPet)
                        }
                        .swipeActions {
                            if env.canWrite(entry) {
                                Button("삭제", role: .destructive) {
                                    if entry.kind == .dose {
                                        try? env.doses.undo(mirror: entry)
                                    } else {
                                        try? env.entries.softDelete(entry)
                                    }
                                }
                            }
                        }
                    }
                } header: {
                    if let first = section.first?.occurredAt {
                        Text(first, format: .dateTime.month().day().weekday())
                    }
                }
            }
        }
        .overlay {
            if sections.isEmpty {
                if isFiltered {
                    ContentUnavailableView.search
                } else {
                    EmptyStateView(title: "아직 기록이 없어요", message: "홈의 빠른 기록이나 + 버튼으로 첫 기록을 남겨 보세요.")
                }
            }
        }
    }
}

extension CDEntry {
    /// 섹션 구분용 날짜 키(기기 시간대 기준).
    @objc var dayIdentifier: String {
        LocalDate(occurredAt ?? .distantPast, in: .current).isoString
    }
}
