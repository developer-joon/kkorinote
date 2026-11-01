import CoreData

/// 코드로 정의한 Core Data 모델. CloudKit 미러링 규칙을 지킨다:
/// 모든 속성 optional 또는 기본값, unique constraint 없음, 모든 관계 optional + inverse, ordered 관계 없음.
/// 공유 단위는 Pet이므로 Pet 아래 객체는 모두 Pet에 관계로 이어진다 (ADR-0002).
///
/// 스키마 변경 규칙: 속성·엔터티 추가만 허용(경량 마이그레이션). 삭제·이름 변경은 새 버전 모델과 ADR이 필요하다.
enum ManagedModel {
    nonisolated(unsafe) static let shared: NSManagedObjectModel = build()

    private static func build() -> NSManagedObjectModel {
        let pet = entity(CDPet.self, [
            uuid("id"), string("name"), string("speciesRaw"), string("speciesOther"), string("breed"),
            string("sexRaw"), string("neuterRaw"), string("birthDate"), bool("birthDateEstimated"),
            string("adoptionDate"), string("homeTimeZoneID"), string("statusRaw", default: "active"),
            string("memorialDate"), binary("photo", external: true), string("registrationNumber"),
            string("microchipNumber"), string("insuranceInfo"), binary("allergies"), binary("conditions"),
            binary("cautions"), bool("heatTrackingEnabled"), int64("sortOrder"), uuid("primaryProviderID"),
            date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let entry = entity(CDEntry.self, [
            uuid("id"), uuid("clientRequestID"), string("kindRaw"), binary("payload"), date("occurredAt"),
            string("note"), string("searchText"), string("authorName"), string("updatedBy"), int64("revision"),
            binary("changeLog"), date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let medication = entity(CDMedication.self, [
            uuid("id"), string("name"), string("typeRaw"), double("doseAmount"), string("doseUnit"),
            string("routeRaw"), string("startDate"), string("endDate"), string("note"),
            binary("photo", external: true), bool("tracksStock"), double("stockQuantity"),
            int64("refillAlertDays", default: 7), date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let schedule = entity(CDDoseSchedule.self, [
            uuid("id"), binary("rule"), string("startDate"), string("endDate"), binary("reminderOffsets"),
            date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let dose = entity(CDDoseEvent.self, [
            uuid("id"), uuid("scheduleID"), date("scheduledAt"), string("statusRaw"), date("completedAt"),
            string("completedBy"), string("skipReason"), string("note"),
            date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let appointment = entity(CDAppointment.self, [
            uuid("id"), string("typeRaw"), string("title"), date("scheduledAt"), string("note"),
            int64("repeatMonths"), binary("reminderOffsets"), string("statusRaw", default: "scheduled"),
            uuid("visitEntryID"), date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let provider = entity(CDProvider.self, [
            uuid("id"), string("name"), string("phone"), string("address"), string("veterinarian"),
            string("note"), date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let attachment = entity(CDAttachment.self, [
            uuid("id"), binary("data", external: true), binary("thumbnail", external: true),
            string("contentType"), string("documentTypeRaw"), string("documentDate"), string("title"),
            date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let tag = entity(CDTag.self, [
            uuid("id"), string("name"), date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let reminder = entity(CDReminder.self, [
            uuid("id"), string("title"), date("fireAt"), string("repeatRaw"), binary("reminderOffsets"),
            bool("isDone"), string("note"), date("createdAt"), date("updatedAt"), date("deletedAt"),
        ])
        let settings = entity(CDAccountSettings.self, [
            uuid("id"), uuid("appAccountToken"), date("deletionRequestedAt"), date("createdAt"), date("updatedAt"),
        ])

        relate(pet, "entries", toMany: true, entry, "pet", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(pet, "medications", toMany: true, medication, "pet", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(pet, "appointments", toMany: true, appointment, "pet", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(pet, "providers", toMany: true, provider, "pet", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(pet, "tags", toMany: true, tag, "pet", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(pet, "reminders", toMany: true, reminder, "pet", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(medication, "schedules", toMany: true, schedule, "medication", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(medication, "doseEvents", toMany: true, dose, "medication", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(entry, "attachments", toMany: true, attachment, "entry", toMany: false, deleteRule: .cascadeDeleteRule)
        relate(entry, "tags", toMany: true, tag, "entries", toMany: true, deleteRule: .nullifyDeleteRule)
        relate(provider, "appointments", toMany: true, appointment, "provider", toMany: false, deleteRule: .nullifyDeleteRule)

        let model = NSManagedObjectModel()
        model.entities = [pet, entry, medication, schedule, dose, appointment, provider, attachment, tag, reminder, settings]
        return model
    }

    // MARK: - Builders

    private static func entity(_ type: NSManagedObject.Type, _ attributes: [NSAttributeDescription]) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = String(describing: type)
        entity.managedObjectClassName = NSStringFromClass(type)
        entity.properties = attributes
        return entity
    }

    private static func attribute(_ name: String, _ type: NSAttributeType, default value: Any? = nil) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = type
        attribute.isOptional = true
        attribute.defaultValue = value
        return attribute
    }

    private static func uuid(_ name: String) -> NSAttributeDescription { attribute(name, .UUIDAttributeType) }
    private static func string(_ name: String, default value: String? = nil) -> NSAttributeDescription {
        attribute(name, .stringAttributeType, default: value)
    }
    private static func date(_ name: String) -> NSAttributeDescription { attribute(name, .dateAttributeType) }
    private static func bool(_ name: String) -> NSAttributeDescription { attribute(name, .booleanAttributeType, default: false) }
    private static func int64(_ name: String, default value: Int64 = 0) -> NSAttributeDescription {
        attribute(name, .integer64AttributeType, default: value)
    }
    private static func double(_ name: String) -> NSAttributeDescription { attribute(name, .doubleAttributeType, default: 0.0) }
    private static func binary(_ name: String, external: Bool = false) -> NSAttributeDescription {
        let attribute = attribute(name, .binaryDataAttributeType)
        attribute.allowsExternalBinaryDataStorage = external
        return attribute
    }

    private static func relate(
        _ source: NSEntityDescription, _ name: String, toMany: Bool,
        _ destination: NSEntityDescription, _ inverseName: String, toMany inverseToMany: Bool,
        deleteRule: NSDeleteRule
    ) {
        let forward = NSRelationshipDescription()
        forward.name = name
        forward.destinationEntity = destination
        forward.isOptional = true
        forward.minCount = 0
        forward.maxCount = toMany ? 0 : 1
        forward.deleteRule = deleteRule

        let inverse = NSRelationshipDescription()
        inverse.name = inverseName
        inverse.destinationEntity = source
        inverse.isOptional = true
        inverse.minCount = 0
        inverse.maxCount = inverseToMany ? 0 : 1
        inverse.deleteRule = .nullifyDeleteRule

        forward.inverseRelationship = inverse
        inverse.inverseRelationship = forward
        source.properties.append(forward)
        destination.properties.append(inverse)
    }
}
