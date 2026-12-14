import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 빠른 기록 바 (FR-ENT-02/03/06). 탭 = 기본값으로 즉시 저장, 길게 누르기 = 상세 입력.
struct QuickLogBar: View {
    let pets: [CDPet]
    @Environment(AppEnvironment.self) private var env
    @State private var choosingPetsFor: EntryKind?
    @State private var confirming: PendingLog?
    @State private var editorMode: EditorRequest?
    @State private var showingMore = false

    private struct PendingLog: Identifiable {
        let id = UUID()
        let kind: EntryKind
        let pets: [CDPet]
    }

    private struct EditorRequest: Identifiable {
        let id = UUID()
        let mode: EntryEditorView.Mode
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("빠른 기록").font(.title3.bold())
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: Spacing.s)], spacing: Spacing.s) {
                ForEach(frequentKinds, id: \.self) { kind in
                    QuickLogButton(kind: kind) { tap(kind) } onLongPress: {
                        editorMode = EditorRequest(mode: .create(petID: env.settings.selectedPetID, kind: kind))
                    }
                    .disabled(targetCandidates.isEmpty)
                }
                QuickLogButton(title: String(localized: "더보기"), symbol: "ellipsis") { showingMore = true } onLongPress: {}
                    .disabled(targetCandidates.isEmpty)
            }
            if targetCandidates.isEmpty {
                Text("보기만 가능한 반려동물이라 기록할 수 없어요.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .sheet(item: $choosingPetsFor) { kind in
            PetMultiPicker(pets: targetCandidates) { chosen in
                choosingPetsFor = nil
                if !chosen.isEmpty { log(kind, for: chosen) }
            }
            .presentationDetents([.medium])
        }
        .sheet(item: $editorMode) { request in
            EntryEditorView(mode: request.mode)
        }
        .sheet(isPresented: $showingMore) {
            EntryEditorView(mode: .create(petID: env.settings.selectedPetID, kind: nil))
        }
        .alert("방금 기록했어요", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }), presenting: confirming) { pending in
            Button("한 번 더 기록") { save(pending.kind, for: pending.pets) }
            Button("취소", role: .cancel) {}
        } message: { pending in
            Text("1분 안에 같은 \(pending.kind.title) 기록이 있어요. 한 번 더 기록할까요?")
        }
    }

    /// 최근 30일 사용 빈도 상위 4개. 같으면 기본 순서(식사·산책·배변·물·미용).
    private var frequentKinds: [EntryKind] {
        let range = DateInterval(start: Date().addingTimeInterval(-30 * 86_400), end: Date().addingTimeInterval(60))
        let counts = EntryKind.quickLoggable.map { kind in
            (kind, (try? env.context.count(for: EntryRepository.timelineRequest(petIDs: nil, kinds: [kind], range: range))) ?? 0)
        }
        return counts.enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
            .prefix(4)
            .map(\.element.0)
    }

    /// 기록 대상: 선택된 반려동물, 또는 "전체"일 때 기록 가능한 모든 반려동물.
    private var targetCandidates: [CDPet] {
        let writable = pets.filter { $0.status == .active && env.canWrite($0) }
        if let id = env.settings.selectedPetID {
            return writable.filter { $0.id == id }
        }
        return writable
    }

    private func tap(_ kind: EntryKind) {
        let candidates = targetCandidates
        if candidates.count > 1 {
            choosingPetsFor = kind
        } else {
            log(kind, for: candidates)
        }
    }

    private func log(_ kind: EntryKind, for targets: [CDPet]) {
        let now = Date()
        let recent = targets.contains { pet in
            guard let id = pet.id else { return false }
            return QuickLogGuard.needsConfirmation(lastLoggedAt: try? env.entries.lastCreatedAt(petID: id, kind: kind), now: now)
        }
        if recent {
            confirming = PendingLog(kind: kind, pets: targets)
        } else {
            save(kind, for: targets)
        }
    }

    private func save(_ kind: EntryKind, for targets: [CDPet]) {
        var saved: [CDEntry] = []
        for pet in targets {
            guard let id = pet.id,
                  let payload = kind.defaultPayload(last: try? env.entries.lastPayload(petID: id, kind: kind)),
                  let entry = try? env.entries.create(EntryDraft(petID: id, payload: payload, occurredAt: Date()), author: env.settings.authorName)
            else { continue }
            saved.append(entry)
        }
        guard let first = saved.first else { return }
        Analytics.track(.quickLogUsed)
        saved.forEach { _ in Analytics.trackEntryCreated() }
        let names = targets.map(\.displayName).joined(separator: ", ")
        let summary = first.decodedPayload?.summary(weightUnit: env.settings.weightUnit) ?? kind.title
        var actions = [Toast.Action(title: String(localized: "되돌리기")) {
            saved.forEach { try? env.trash.deletePermanently($0) }
        }]
        if saved.count == 1 {
            actions.append(Toast.Action(title: String(localized: "편집")) {
                editorMode = EditorRequest(mode: .edit(first))
            })
        }
        env.toasts.show(Toast(message: String(localized: "\(names) \(summary) 기록"), actions: actions))
    }
}

extension EntryKind: @retroactive Identifiable {
    public var id: String { rawValue }
}

struct QuickLogButton: View {
    let title: String
    let symbol: String
    var tint: Color = .accentColor
    var tintBackground: Color = .cardBackground
    let action: () -> Void
    let onLongPress: () -> Void

    init(kind: EntryKind, action: @escaping () -> Void, onLongPress: @escaping () -> Void) {
        title = kind.title
        symbol = kind.symbolName
        tint = kind.tint
        tintBackground = kind.tintBackground
        self.action = action
        self.onLongPress = onLongPress
    }

    init(title: String, symbol: String, action: @escaping () -> Void, onLongPress: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
        self.onLongPress = onLongPress
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: symbol).font(.title3).foregroundStyle(tint)
                Text(title).font(.caption).lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(tintBackground, in: .rect(cornerRadius: Radius.card))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture().onEnded { _ in onLongPress() })
        .accessibilityHint("두 번 탭하면 바로 기록돼요. 자세히 입력하려면 길게 누르세요.")
        .accessibilityAction(named: "자세히 입력", onLongPress)
    }
}

struct PetMultiPicker: View {
    let pets: [CDPet]
    let onDone: ([CDPet]) -> Void
    @State private var selected: Set<NSManagedObjectID> = []

    var body: some View {
        NavigationStack {
            List(pets) { pet in
                Button {
                    if selected.contains(pet.objectID) { selected.remove(pet.objectID) } else { selected.insert(pet.objectID) }
                } label: {
                    HStack {
                        PetAvatar(pet: pet, size: 36)
                        Text(pet.displayName)
                        Spacer()
                        Image(systemName: selected.contains(pet.objectID) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(.tint)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected.contains(pet.objectID) ? .isSelected : [])
            }
            .navigationTitle("누구의 기록인가요?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { onDone([]) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("기록") { onDone(pets.filter { selected.contains($0.objectID) }) }.disabled(selected.isEmpty)
                }
            }
        }
    }
}
