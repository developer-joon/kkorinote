import CoreData
import Foundation
import KkoriDomain

/// 전체 데이터 내보내기 형식 (FR-SET-05). 기계가 읽는 원본이며 스키마 버전을 포함한다.
public struct ExportDocument: Codable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var exportedAt: Date
    public var app: String
    public var pets: [Pet]

    public struct Pet: Codable, Sendable {
        public var id: UUID
        public var name: String
        public var species: String
        public var speciesOther: String?
        public var breed: String?
        public var sex: String?
        public var neutered: String?
        public var birthDate: String?
        public var birthDateEstimated: Bool
        public var adoptionDate: String?
        public var homeTimeZone: String
        public var status: String
        public var memorialDate: String?
        public var registrationNumber: String?
        public var microchipNumber: String?
        public var insuranceInfo: String?
        /// 주치의 병원(`providers` 중 하나의 id).
        public var primaryProviderID: UUID?
        public var allergies: [String]
        public var conditions: [String]
        public var cautions: [String]
        public var entries: [Entry]
        public var medications: [Medication]
        public var appointments: [Appointment]
        public var providers: [Provider]
        public var reminders: [Reminder]
    }

    public struct Entry: Codable, Sendable {
        public var id: UUID
        public var kind: String
        public var occurredAt: Date
        public var payload: EntryPayload?
        public var note: String?
        public var author: String?
        public var createdAt: Date?
        public var updatedAt: Date?
        public var attachments: [Attachment]
    }

    public struct Attachment: Codable, Sendable {
        public var id: UUID
        public var file: String
        public var contentType: String?
        public var documentType: String
        public var title: String?
    }

    public struct Medication: Codable, Sendable {
        public var id: UUID
        public var name: String
        public var type: String?
        public var doseAmount: Double
        public var doseUnit: String?
        public var route: String?
        public var startDate: String?
        public var endDate: String?
        public var note: String?
        public var schedules: [Schedule]
        public var doses: [Dose]
    }

    public struct Schedule: Codable, Sendable {
        public var id: UUID
        public var rule: RecurrenceRule?
        public var startDate: String?
        public var endDate: String?
        public var reminderOffsetMinutes: [Int]
    }

    public struct Dose: Codable, Sendable {
        public var id: UUID
        public var scheduledAt: Date?
        public var status: String?
        public var completedAt: Date?
        public var completedBy: String?
        public var skipReason: String?
    }

    public struct Appointment: Codable, Sendable {
        public var id: UUID
        public var type: String
        public var title: String?
        public var scheduledAt: Date?
        public var status: String
        public var provider: String?
        public var note: String?
    }

    public struct Provider: Codable, Sendable {
        public var id: UUID
        public var name: String
        public var phone: String?
        public var address: String?
        public var veterinarian: String?
        public var note: String?
    }

    public struct Reminder: Codable, Sendable {
        public var id: UUID
        public var title: String
        public var fireAt: Date?
        public var repeatRule: String
        public var isDone: Bool
    }
}

public enum ExportBuilder {
    /// 삭제(휴지통)된 항목은 제외한다.
    public static func document(pets: [CDPet], exportedAt: Date = Date()) throws -> ExportDocument {
        ExportDocument(
            schemaVersion: ExportDocument.currentSchemaVersion, exportedAt: exportedAt, app: "KkoriNote",
            pets: pets.filter { $0.deletedAt == nil }.map(pet))
    }

    public static func json(_ document: ExportDocument) throws -> Data {
        let encoder = JSONEncoder.kkori
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document)
    }

    /// 첨부 파일 이름(내보내기 폴더 안 상대 경로).
    public static func fileName(for attachment: CDAttachment) -> String {
        let ext: String
        switch attachment.contentType {
        case "com.adobe.pdf": ext = "pdf"
        case "public.heic": ext = "heic"
        case "public.jpeg": ext = "jpg"
        case "public.png": ext = "png"
        default: ext = "bin"
        }
        return "attachments/\(attachment.id?.uuidString ?? UUID().uuidString).\(ext)"
    }

    static func pet(_ pet: CDPet) -> ExportDocument.Pet {
        let live = { (date: Date?) in date == nil }
        return ExportDocument.Pet(
            id: pet.id ?? UUID(), name: pet.name ?? "", species: pet.species.rawValue, speciesOther: pet.speciesOther,
            breed: pet.breed, sex: pet.sexRaw, neutered: pet.neuterRaw, birthDate: pet.birthDate,
            birthDateEstimated: pet.birthDateEstimated, adoptionDate: pet.adoptionDate, homeTimeZone: pet.homeTimeZone.identifier,
            status: pet.status.rawValue, memorialDate: pet.memorialDate, registrationNumber: pet.registrationNumber,
            microchipNumber: pet.microchipNumber, insuranceInfo: pet.insuranceInfo,
            primaryProviderID: pet.primaryProvider?.id, allergies: pet.allergyList,
            conditions: pet.conditionList, cautions: pet.cautionList,
            entries: (pet.entries ?? []).filter { live($0.deletedAt) }
                .sorted { ($0.occurredAt ?? .distantPast) < ($1.occurredAt ?? .distantPast) }
                .map(entry),
            medications: (pet.medications ?? []).filter { live($0.deletedAt) }.map(medication),
            appointments: (pet.appointments ?? []).filter { live($0.deletedAt) }.map { a in
                ExportDocument.Appointment(id: a.id ?? UUID(), type: a.type.rawValue, title: a.title, scheduledAt: a.scheduledAt,
                                           status: a.status.rawValue, provider: a.provider?.name, note: a.note)
            },
            providers: (pet.providers ?? []).filter { live($0.deletedAt) }.map { p in
                ExportDocument.Provider(id: p.id ?? UUID(), name: p.name ?? "", phone: p.phone, address: p.address,
                                        veterinarian: p.veterinarian, note: p.note)
            },
            reminders: (pet.reminders ?? []).filter { live($0.deletedAt) }.map { r in
                ExportDocument.Reminder(id: r.id ?? UUID(), title: r.title ?? "", fireAt: r.fireAt, repeatRule: r.repeatRule.rawValue, isDone: r.isDone)
            })
    }

    static func entry(_ entry: CDEntry) -> ExportDocument.Entry {
        ExportDocument.Entry(
            id: entry.id ?? UUID(), kind: entry.kindRaw ?? "", occurredAt: entry.occurredAt ?? .distantPast,
            payload: entry.decodedPayload, note: entry.note, author: entry.authorName,
            createdAt: entry.createdAt, updatedAt: entry.updatedAt,
            attachments: entry.liveAttachments.map { a in
                ExportDocument.Attachment(id: a.id ?? UUID(), file: fileName(for: a), contentType: a.contentType,
                                          documentType: a.documentType.rawValue, title: a.title)
            })
    }

    static func medication(_ m: CDMedication) -> ExportDocument.Medication {
        ExportDocument.Medication(
            id: m.id ?? UUID(), name: m.name ?? "", type: m.typeRaw, doseAmount: m.doseAmount, doseUnit: m.doseUnit,
            route: m.routeRaw, startDate: m.startDate, endDate: m.endDate, note: m.note,
            schedules: m.activeSchedules.map { s in
                ExportDocument.Schedule(id: s.id ?? UUID(), rule: s.decodedRule, startDate: s.startDate, endDate: s.endDate,
                                        reminderOffsetMinutes: s.reminderOffsetMinutes)
            },
            doses: (m.doseEvents ?? []).filter { $0.deletedAt == nil }
                .sorted { ($0.scheduledAt ?? $0.completedAt ?? .distantPast) < ($1.scheduledAt ?? $1.completedAt ?? .distantPast) }
                .map { d in
                    ExportDocument.Dose(id: d.id ?? UUID(), scheduledAt: d.scheduledAt, status: d.statusRaw, completedAt: d.completedAt,
                                        completedBy: d.completedBy, skipReason: d.skipReason)
                })
    }
}

/// RFC 4180 CSV. 스프레드시트 수식 실행을 막기 위해 =,+,-,@로 시작하는 값 앞에 '를 붙인다.
public enum CSV {
    public static func row(_ fields: [String]) -> String {
        fields.map(escape).joined(separator: ",")
    }

    static func escape(_ field: String) -> String {
        var value = field
        if let first = value.first, "=+-@".contains(first) { value = "'" + value }
        if value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
}
