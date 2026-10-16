import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence

/// 앱·위젯·App Intent가 함께 쓰는 저장소와 설정 (App Group).
enum SharedStore {
    static var appGroup: String { Bundle.main.object(forInfoDictionaryKey: "KkoriAppGroup") as? String ?? "" }

    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    static var directory: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appending(path: "Store", directoryHint: .isDirectory)
            ?? URL.applicationSupportDirectory.appending(path: "Store", directoryHint: .isDirectory)
    }

    /// 앱 프로세스에서는 앱의 저장소를, 확장에서는 같은 파일을 CloudKit 없이 연다.
    static var controllerProvider: () -> PersistenceController = {
        extensionController
    }

    private static let extensionController = PersistenceController(mode: .extensionReader(directory: directory))

    static var authorName: String? {
        let name = defaults.string(forKey: "caregiverName")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? nil : name
    }

    static var selectedPetID: UUID? {
        defaults.string(forKey: "selectedPetID").flatMap(UUID.init(uuidString:))
    }

    static var showMedicationNames: Bool { defaults.bool(forKey: "showMedicationNamesInNotifications") }

    static var isPro: Bool { defaults.string(forKey: "cachedEntitlement") == Entitlement.pro.rawValue }

    static var weightUnit: WeightUnit {
        defaults.string(forKey: "weightUnit").flatMap(WeightUnit.init(rawValue:)) ?? .kg
    }
}
