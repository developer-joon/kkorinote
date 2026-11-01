import CoreData
import Foundation
import KkoriDomain

// NSManagedObject 서브클래스. 속성 정의는 ManagedModel과 일치해야 한다.
// 날짜만 의미 있는 값(생일, 약 시작일 등)은 LocalDate.isoString 문자열로 저장한다.

@objc(CDPet)
public final class CDPet: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var name: String?
    @NSManaged public var speciesRaw: String?
    @NSManaged public var speciesOther: String?
    @NSManaged public var breed: String?
    @NSManaged public var sexRaw: String?
    @NSManaged public var neuterRaw: String?
    @NSManaged public var birthDate: String?
    @NSManaged public var birthDateEstimated: Bool
    @NSManaged public var adoptionDate: String?
    @NSManaged public var homeTimeZoneID: String?
    @NSManaged public var statusRaw: String?
    @NSManaged public var memorialDate: String?
    @NSManaged public var photo: Data?
    @NSManaged public var registrationNumber: String?
    @NSManaged public var microchipNumber: String?
    @NSManaged public var insuranceInfo: String?
    @NSManaged public var allergies: Data?
    @NSManaged public var conditions: Data?
    @NSManaged public var cautions: Data?
    @NSManaged public var heatTrackingEnabled: Bool
    @NSManaged public var sortOrder: Int64
    /// 주치의 병원(같은 반려동물의 CDProvider.id). 관계 대신 ID로 둬서 병원 삭제·공유 병합과 무관하게 한다 (FR-PET-05).
    @NSManaged public var primaryProviderID: UUID?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var entries: Set<CDEntry>?
    @NSManaged public var medications: Set<CDMedication>?
    @NSManaged public var appointments: Set<CDAppointment>?
    @NSManaged public var providers: Set<CDProvider>?
    @NSManaged public var tags: Set<CDTag>?
    @NSManaged public var reminders: Set<CDReminder>?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDPet> { NSFetchRequest(entityName: "CDPet") }

    public var species: Species {
        get { Species(rawValue: speciesRaw ?? "") ?? .other }
        set { speciesRaw = newValue.rawValue }
    }
    public var sex: Sex {
        get { Sex(rawValue: sexRaw ?? "") ?? .unknown }
        set { sexRaw = newValue.rawValue }
    }
    public var neuter: NeuterStatus {
        get { NeuterStatus(rawValue: neuterRaw ?? "") ?? .unknown }
        set { neuterRaw = newValue.rawValue }
    }
    public var status: PetStatus {
        get { PetStatus(rawValue: statusRaw ?? "") ?? .active }
        set { statusRaw = newValue.rawValue }
    }
    public var homeTimeZone: TimeZone {
        homeTimeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current
    }
    public var birthLocalDate: LocalDate? {
        get { birthDate.flatMap(LocalDate.init(isoString:)) }
        set { birthDate = newValue?.isoString }
    }
    public var allergyList: [String] {
        get { StringList.decode(allergies) }
        set { allergies = StringList.encode(newValue) }
    }
    public var conditionList: [String] {
        get { StringList.decode(conditions) }
        set { conditions = StringList.encode(newValue) }
    }
    public var cautionList: [String] {
        get { StringList.decode(cautions) }
        set { cautions = StringList.encode(newValue) }
    }
    public var displayName: String { name ?? "" }
    /// 지정된 주치의 병원. 병원이 삭제됐으면 nil.
    public var primaryProvider: CDProvider? {
        guard let id = primaryProviderID else { return nil }
        return providers?.first { $0.id == id && $0.deletedAt == nil }
    }
}

@objc(CDEntry)
public final class CDEntry: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var clientRequestID: UUID?
    @NSManaged public var kindRaw: String?
    @NSManaged public var payload: Data?
    @NSManaged public var occurredAt: Date?
    @NSManaged public var note: String?
    @NSManaged public var searchText: String?
    @NSManaged public var authorName: String?
    @NSManaged public var updatedBy: String?
    @NSManaged public var revision: Int64
    @NSManaged public var changeLog: Data?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var pet: CDPet?
    @NSManaged public var attachments: Set<CDAttachment>?
    @NSManaged public var tags: Set<CDTag>?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDEntry> { NSFetchRequest(entityName: "CDEntry") }

    public var kind: EntryKind? { kindRaw.flatMap(EntryKind.init(rawValue:)) }

    public var decodedPayload: EntryPayload? {
        payload.flatMap { try? JSONDecoder().decode(EntryPayload.self, from: $0) }
    }

    public var decodedChangeLog: [ChangeLogItem] {
        changeLog.flatMap { try? JSONDecoder.kkori.decode([ChangeLogItem].self, from: $0) } ?? []
    }

    public var liveAttachments: [CDAttachment] {
        (attachments ?? []).filter { $0.deletedAt == nil }.sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }
}

@objc(CDMedication)
public final class CDMedication: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var name: String?
    @NSManaged public var typeRaw: String?
    @NSManaged public var doseAmount: Double
    @NSManaged public var doseUnit: String?
    @NSManaged public var routeRaw: String?
    @NSManaged public var startDate: String?
    @NSManaged public var endDate: String?
    @NSManaged public var note: String?
    @NSManaged public var photo: Data?
    @NSManaged public var tracksStock: Bool
    @NSManaged public var stockQuantity: Double
    @NSManaged public var refillAlertDays: Int64
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var pet: CDPet?
    @NSManaged public var schedules: Set<CDDoseSchedule>?
    @NSManaged public var doseEvents: Set<CDDoseEvent>?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDMedication> { NSFetchRequest(entityName: "CDMedication") }

    public var activeSchedules: [CDDoseSchedule] {
        (schedules ?? []).filter { $0.deletedAt == nil }.sorted { ($0.startDate ?? "") < ($1.startDate ?? "") }
    }
}

@objc(CDDoseSchedule)
public final class CDDoseSchedule: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var rule: Data?
    @NSManaged public var startDate: String?
    @NSManaged public var endDate: String?
    @NSManaged public var reminderOffsets: Data?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var medication: CDMedication?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDDoseSchedule> { NSFetchRequest(entityName: "CDDoseSchedule") }

    public var decodedRule: RecurrenceRule? {
        rule.flatMap { try? JSONDecoder().decode(RecurrenceRule.self, from: $0) }
    }

    /// 알림 미리 받기(분). 0 = 정시.
    public var reminderOffsetMinutes: [Int] {
        get { reminderOffsets.flatMap { try? JSONDecoder().decode([Int].self, from: $0) } ?? [0] }
        set { reminderOffsets = try? JSONEncoder().encode(newValue) }
    }

    /// 도메인 계산용 값. 일정의 시간대는 반려동물 거주 시간대다 (ADR-0006).
    public var spec: DoseScheduleSpec? {
        guard let id, let rule = decodedRule, let start = startDate.flatMap(LocalDate.init(isoString:)) else { return nil }
        return DoseScheduleSpec(id: id, rule: rule, startDate: start,
                                endDate: endDate.flatMap(LocalDate.init(isoString:)),
                                timeZone: medication?.pet?.homeTimeZone ?? .current)
    }
}

public typealias DoseStatus = RecordedDoseStatus

@objc(CDDoseEvent)
public final class CDDoseEvent: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var scheduleID: UUID?
    @NSManaged public var scheduledAt: Date?
    @NSManaged public var statusRaw: String?
    @NSManaged public var completedAt: Date?
    @NSManaged public var completedBy: String?
    @NSManaged public var skipReason: String?
    @NSManaged public var note: String?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var medication: CDMedication?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDDoseEvent> { NSFetchRequest(entityName: "CDDoseEvent") }

    public var status: DoseStatus? {
        get { statusRaw.flatMap(DoseStatus.init(rawValue:)) }
        set { statusRaw = newValue?.rawValue }
    }
}

@objc(CDAppointment)
public final class CDAppointment: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var typeRaw: String?
    @NSManaged public var title: String?
    @NSManaged public var scheduledAt: Date?
    @NSManaged public var note: String?
    @NSManaged public var repeatMonths: Int64
    @NSManaged public var reminderOffsets: Data?
    @NSManaged public var statusRaw: String?
    @NSManaged public var visitEntryID: UUID?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var pet: CDPet?
    @NSManaged public var provider: CDProvider?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDAppointment> { NSFetchRequest(entityName: "CDAppointment") }

    public var reminderOffsetMinutes: [Int] {
        get { reminderOffsets.flatMap { try? JSONDecoder().decode([Int].self, from: $0) } ?? [60, 1440] }
        set { reminderOffsets = try? JSONEncoder().encode(newValue) }
    }
}

@objc(CDProvider)
public final class CDProvider: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var name: String?
    @NSManaged public var phone: String?
    @NSManaged public var address: String?
    @NSManaged public var veterinarian: String?
    @NSManaged public var note: String?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var pet: CDPet?
    @NSManaged public var appointments: Set<CDAppointment>?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDProvider> { NSFetchRequest(entityName: "CDProvider") }
}

@objc(CDAttachment)
public final class CDAttachment: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var data: Data?
    @NSManaged public var thumbnail: Data?
    @NSManaged public var contentType: String?
    @NSManaged public var documentTypeRaw: String?
    @NSManaged public var documentDate: String?
    @NSManaged public var title: String?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var entry: CDEntry?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDAttachment> { NSFetchRequest(entityName: "CDAttachment") }
}

@objc(CDTag)
public final class CDTag: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var name: String?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var pet: CDPet?
    @NSManaged public var entries: Set<CDEntry>?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDTag> { NSFetchRequest(entityName: "CDTag") }
}

@objc(CDReminder)
public final class CDReminder: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var title: String?
    @NSManaged public var fireAt: Date?
    @NSManaged public var repeatRaw: String?
    @NSManaged public var reminderOffsets: Data?
    @NSManaged public var isDone: Bool
    @NSManaged public var note: String?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?
    @NSManaged public var deletedAt: Date?
    @NSManaged public var pet: CDPet?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDReminder> { NSFetchRequest(entityName: "CDReminder") }
}

/// 개인 iCloud 저장소에만 존재하는 앱 설정 (공유되지 않는다, ADR-0003).
@objc(CDAccountSettings)
public final class CDAccountSettings: NSManagedObject {
    @NSManaged public var id: UUID?
    @NSManaged public var appAccountToken: UUID?
    @NSManaged public var deletionRequestedAt: Date?
    @NSManaged public var createdAt: Date?
    @NSManaged public var updatedAt: Date?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDAccountSettings> { NSFetchRequest(entityName: "CDAccountSettings") }
}

enum StringList {
    static func decode(_ data: Data?) -> [String] {
        data.flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
    }

    static func encode(_ list: [String]) -> Data? {
        let cleaned = list.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return cleaned.isEmpty ? nil : try? JSONEncoder().encode(cleaned)
    }
}

extension JSONEncoder {
    public static var kkori: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    public static var kkori: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
