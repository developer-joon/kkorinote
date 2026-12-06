import CloudKit
import CoreData
import Foundation
import KkoriDomain

/// Core Data + CloudKit 스택. 개인 저장소(내 반려동물)와 공유 저장소(공유받은 반려동물) 두 개를 쓴다 (ADR-0002).
public final class PersistenceController: @unchecked Sendable {
    public enum Mode: Sendable {
        /// 테스트·미리보기용.
        case inMemory
        /// iCloud 없이 로컬에만 저장 (iCloud 로그아웃 상태).
        case local(directory: URL)
        /// iCloud 동기화. `directory`는 위젯과 함께 쓰는 App Group 폴더.
        case cloudKit(containerIdentifier: String, directory: URL)
        /// 위젯·App Intent 확장: 앱이 만든 저장소 파일을 CloudKit 연결 없이 연다. 변경은 앱이 이력으로 받아 동기화한다.
        case extensionReader(directory: URL)
    }

    public enum StoreName {
        public static let privateStore = "private.sqlite"
        public static let sharedStore = "shared.sqlite"
    }

    public let container: NSPersistentCloudKitContainer
    public let mode: Mode
    public private(set) var privateStore: NSPersistentStore?
    public private(set) var sharedStore: NSPersistentStore?
    public private(set) var loadError: Error?

    public var viewContext: NSManagedObjectContext { container.viewContext }

    public init(mode: Mode) {
        self.mode = mode
        container = NSPersistentCloudKitContainer(name: "KkoriNote", managedObjectModel: ManagedModel.shared)

        switch mode {
        case .inMemory:
            let description = NSPersistentStoreDescription(url: URL(fileURLWithPath: "/dev/null"))
            container.persistentStoreDescriptions = [description]
        case .local(let directory):
            container.persistentStoreDescriptions = [Self.description(at: directory.appending(path: StoreName.privateStore))]
        case .extensionReader(let directory):
            let shared = directory.appending(path: StoreName.sharedStore)
            var descriptions = [Self.description(at: directory.appending(path: StoreName.privateStore))]
            if FileManager.default.fileExists(atPath: shared.path) {
                descriptions.append(Self.description(at: shared))
            }
            container.persistentStoreDescriptions = descriptions
        case .cloudKit(let identifier, let directory):
            let privateDescription = Self.description(at: directory.appending(path: StoreName.privateStore))
            let privateOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: identifier)
            privateOptions.databaseScope = .private
            privateDescription.cloudKitContainerOptions = privateOptions

            let sharedDescription = Self.description(at: directory.appending(path: StoreName.sharedStore))
            let sharedOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: identifier)
            sharedOptions.databaseScope = .shared
            sharedDescription.cloudKitContainerOptions = sharedOptions

            container.persistentStoreDescriptions = [privateDescription, sharedDescription]
        }

        container.loadPersistentStores { [self] description, error in
            if let error {
                loadError = error
                return
            }
            guard let url = description.url, let store = container.persistentStoreCoordinator.persistentStore(for: url) else { return }
            if description.cloudKitContainerOptions?.databaseScope == .shared || url.lastPathComponent == StoreName.sharedStore {
                sharedStore = store
            } else {
                privateStore = store
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
        container.viewContext.name = "viewContext"
        container.viewContext.transactionAuthor = {
            if case .extensionReader = mode { return "extension" }
            return "app"
        }()
    }

    #if DEBUG
    /// CloudKit Development 스키마에 모든 레코드 타입·필드를 만든다(값을 저장한 적 없는 필드 포함).
    /// Production 배포 직전에 한 번 실행한다. 실제 저장소를 건드리지 않도록 임시 저장소로 연다.
    public static func initializeCloudKitSchema(containerIdentifier: String) throws {
        let container = NSPersistentCloudKitContainer(name: "KkoriNoteSchema", managedObjectModel: ManagedModel.shared)
        let description = description(at: FileManager.default.temporaryDirectory.appending(path: "SchemaInit/Schema.sqlite"))
        let options = NSPersistentCloudKitContainerOptions(containerIdentifier: containerIdentifier)
        options.databaseScope = .private
        description.cloudKitContainerOptions = options
        container.persistentStoreDescriptions = [description]
        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }
        try container.initializeCloudKitSchema(options: [])
    }
    #endif

    private static func description(at url: URL) -> NSPersistentStoreDescription {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let description = NSPersistentStoreDescription(url: url)
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        #if os(iOS)
        // 백그라운드 알림·위젯이 잠금 상태에서도 읽을 수 있어야 한다.
        description.setOption(FileProtectionType.completeUntilFirstUserAuthentication as NSObject, forKey: NSPersistentStoreFileProtectionKey)
        #endif
        return description
    }

    /// 객체가 공유 저장소에 있으면 공유받은 반려동물이다.
    public func isShared(_ object: NSManagedObject) -> Bool {
        guard let sharedStore else { return false }
        return object.objectID.persistentStore == sharedStore
    }
}

/// 쓰기 권한 검사. UI가 아니라 저장소 경계에서 강제한다 (SECURITY 원칙, ADR-0002).
public protocol WritePermissionChecking: Sendable {
    func canWrite(_ object: NSManagedObject) -> Bool
}

public struct AllowAllPermissions: WritePermissionChecking {
    public init() {}
    public func canWrite(_ object: NSManagedObject) -> Bool { true }
}

/// 모든 쓰기를 막는다 (전체 삭제 유예 중).
public struct ReadOnlyPermissions: WritePermissionChecking {
    public init() {}
    public func canWrite(_ object: NSManagedObject) -> Bool { false }
}

/// CloudKit 공유 참여 권한(읽기 전용 여부)을 따른다.
public struct CloudKitPermissions: WritePermissionChecking, @unchecked Sendable {
    let container: NSPersistentCloudKitContainer

    public init(controller: PersistenceController) {
        container = controller.container
    }

    public func canWrite(_ object: NSManagedObject) -> Bool {
        container.canUpdateRecord(forManagedObjectWith: object.objectID)
    }
}

public enum PersistenceError: Error, Equatable {
    case readOnly
    case notFound
    case invalidInput(String)
}

extension NSManagedObjectContext {
    /// 관련 객체와 같은 저장소에 새 객체를 넣는다. 공유받은 반려동물의 하위 객체는 공유 저장소에 있어야 한다.
    func insert<T: NSManagedObject>(_ type: T.Type, alongside related: NSManagedObject?) -> T {
        let object = T(context: self)
        if let store = related?.objectID.persistentStore {
            assign(object, to: store)
        }
        return object
    }

    func saveIfNeeded() throws {
        if hasChanges { try save() }
    }
}
