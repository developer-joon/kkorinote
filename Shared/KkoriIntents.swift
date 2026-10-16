import AppIntents
import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence
import WidgetKit

/// 위젯 버튼·단축어에서 투약 완료 (FR-HOM-04/05). 앱을 열지 않는다.
struct CompleteDoseIntent: AppIntent {
    static let title: LocalizedStringResource = "투약 완료"
    static let isDiscoverable = false

    @Parameter(title: "약") var medicationID: String
    @Parameter(title: "일정") var scheduleID: String
    @Parameter(title: "예정 시각") var scheduledAt: Double

    init() {}

    init(medicationID: UUID, scheduleID: UUID, scheduledAt: Date) {
        self.medicationID = medicationID.uuidString
        self.scheduleID = scheduleID.uuidString
        self.scheduledAt = scheduledAt.timeIntervalSince1970
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let context = SharedStore.controllerProvider().viewContext
        guard let medicationUUID = UUID(uuidString: medicationID), let scheduleUUID = UUID(uuidString: scheduleID) else { return .result() }
        let request = CDMedication.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@ AND deletedAt == nil", medicationUUID as CVarArg)
        guard let medication = try context.fetch(request).first else { return .result() }
        _ = try DoseRepository(context: context).complete(
            medication: medication, scheduleID: scheduleUUID, scheduledAt: Date(timeIntervalSince1970: scheduledAt),
            at: Date(), by: SharedStore.authorName)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// 빠른 기록 종류 (단축어용).
enum QuickLogKind: String, AppEnum {
    case meal, walk, potty, water

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "기록 종류"
    static let caseDisplayRepresentations: [QuickLogKind: DisplayRepresentation] = [
        .meal: "식사", .walk: "산책", .potty: "배변", .water: "물",
    ]

    var entryKind: EntryKind {
        switch self {
        case .meal: .meal
        case .walk: .walk
        case .potty: .potty
        case .water: .water
        }
    }
}

struct PetEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "반려동물"
    static let defaultQuery = PetQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct PetQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [PetEntity] {
        try allPets().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [PetEntity] {
        try allPets()
    }

    @MainActor
    private func allPets() throws -> [PetEntity] {
        let context = SharedStore.controllerProvider().viewContext
        return try context.fetch(PetRepository.visiblePetsRequest())
            .filter { $0.status == .active }
            .compactMap { pet in pet.id.map { PetEntity(id: $0, name: pet.displayName) } }
    }
}

/// "꼬리노트에 콩이 산책 기록해 줘" (FR-HOM-05). 같은 유형의 마지막 값을 기본값으로 저장한다.
struct LogEntryIntent: AppIntent {
    static let title: LocalizedStringResource = "빠른 기록"
    static let description = IntentDescription("식사·산책·배변·물을 바로 기록해요.")

    @Parameter(title: "종류") var kind: QuickLogKind
    @Parameter(title: "반려동물") var pet: PetEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$pet) \(\.$kind) 기록")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = SharedStore.controllerProvider().viewContext
        let pets = try context.fetch(PetRepository.visiblePetsRequest()).filter { $0.status == .active }
        let target = pets.first { $0.id == pet?.id } ?? pets.first { $0.id == SharedStore.selectedPetID } ?? (pets.count == 1 ? pets.first : nil)
        guard let target, let petID = target.id else {
            throw $pet.needsValueError("어느 반려동물의 기록인가요?")
        }
        let repository = EntryRepository(context: context)
        let entryKind = kind.entryKind
        let last = try repository.lastPayload(petID: petID, kind: entryKind)
        let payload: EntryPayload
        switch entryKind {
        case .meal: payload = last.flatMap { if case .meal = $0 { $0 } else { nil } } ?? .meal(.init())
        case .walk: payload = last.flatMap { if case .walk = $0 { $0 } else { nil } } ?? .walk(.init())
        case .water: payload = .water(.init())
        default: payload = .potty(.init())
        }
        try repository.create(EntryDraft(petID: petID, payload: payload, occurredAt: Date()), author: SharedStore.authorName)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "\(target.displayName) 기록을 남겼어요.")
    }
}

/// "꼬리노트 다음 투약 완료" — 오늘 가장 이른 미완료 투약을 완료한다.
struct CompleteNextDoseIntent: AppIntent {
    static let title: LocalizedStringResource = "다음 투약 완료"
    static let description = IntentDescription("오늘 가장 먼저 해야 할 투약을 완료로 기록해요.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = SharedStore.controllerProvider().viewContext
        let now = Date()
        let entries = try DoseAgenda(context: context).entries(petIDs: SharedStore.selectedPetID.map { [$0] }, in: DoseAgenda.today(now: now), now: now)
        guard let next = entries.first(where: { $0.item.state == .pending || $0.item.state == .late }) else {
            return .result(dialog: "오늘 남은 투약이 없어요.")
        }
        _ = try DoseRepository(context: context).complete(
            medication: next.medication, scheduleID: next.item.scheduleID, scheduledAt: next.item.scheduledAt, at: now, by: SharedStore.authorName)
        WidgetCenter.shared.reloadAllTimelines()
        let pet = next.pet?.displayName ?? ""
        return .result(dialog: "\(pet) \(next.item.scheduledAt.formatted(date: .omitted, time: .shortened)) 투약을 완료했어요.")
    }
}
