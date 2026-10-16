import WidgetKit
import CloudKit
import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence
import Observation

/// 앱 전역 의존성. 화면은 이 객체를 통해 저장소·설정·권한에 접근한다(테스트·미리보기에서 교체 가능).
@Observable
final class AppEnvironment {
    let persistence: PersistenceController
    let settings: AppSettings
    @ObservationIgnored private let basePermissions: WritePermissionChecking
    /// 전체 삭제 유예 중이면 삭제 예정 시각. 이 동안 앱은 읽기 전용이다 (FR-SET-06).
    private(set) var deletionDueDate: Date?
    let toasts = ToastCenter()
    let network = NetworkMonitor()
    /// 구독 권한. PurchaseService가 갱신한다. 마지막 값을 기억해 오프라인 실행에서도 유지한다.
    var entitlement: Entitlement = .free
    @ObservationIgnored private(set) var purchases: PurchaseService!
    let iCloudAvailable: Bool
    @ObservationIgnored private(set) var notifications: NotificationService!
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(persistence: PersistenceController, settings: AppSettings, iCloudAvailable: Bool) {
        self.persistence = persistence
        self.settings = settings
        self.iCloudAvailable = iCloudAvailable
        if case .cloudKit = persistence.mode {
            basePermissions = CloudKitPermissions(controller: persistence)
        } else {
            basePermissions = AllowAllPermissions()
        }
        sync = SyncMonitor(container: persistence.container, isCloudEnabled: {
            if case .cloudKit = persistence.mode { return true }
            return false
        }())
        entitlement = settings.cachedEntitlement
        ai = AIService(settings: settings)
        purchases = PurchaseService(appAccountToken: { [unowned self] in self.settings.appAccountToken }) { [unowned self] value in
            if self.entitlement != value {
                self.entitlement = value
                self.settings.cachedEntitlement = value
                self.notifications.scheduleSoon()
            }
        }
        sharing = ShareService(persistence: persistence, defaults: settings.defaults)
        notifications = NotificationService(env: self)
        notifications.extraPlanners = [{ [unowned self] now in try ScheduleNotifications.plan(env: self, now: now) }]
        observeChanges()
    }

    /// 저장·원격 변경이 생기면 중복을 정리하고 알림을 다시 계산한다.
    private func observeChanges() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSManagedObjectContextDidSave, object: persistence.viewContext, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.notifications.scheduleSoon()
                WidgetCenter.shared.reloadAllTimelines()
            }
        })
        observers.append(center.addObserver(forName: .NSPersistentStoreRemoteChange, object: persistence.container.persistentStoreCoordinator, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleRemoteChange() }
        })
        for name in [Notification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange, .NSCalendarDayChanged] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.notifications.scheduleSoon() }
            })
        }
    }

    private func handleRemoteChange() {
        mergeExtensionChanges()
        try? Deduplicator.run(in: context)
        notifications.scheduleSoon()
    }

    /// 위젯·단축어(다른 프로세스)가 저장한 변경을 화면에 반영한다(영구 이력 기반).
    func mergeExtensionChanges() {
        let key = "historyToken"
        let defaults = settings.defaults
        let token = defaults.data(forKey: key).flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSPersistentHistoryToken.self, from: $0) }
        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: token)
        if let fetch = NSPersistentHistoryTransaction.fetchRequest {
            fetch.predicate = NSPredicate(format: "author == %@", "extension")
            request.fetchRequest = fetch
        }
        let background = persistence.container.newBackgroundContext()
        let transactions = (try? background.execute(request) as? NSPersistentHistoryResult)?.result as? [NSPersistentHistoryTransaction] ?? []
        for transaction in transactions {
            context.mergeChanges(fromContextDidSave: transaction.objectIDNotification())
        }
        if let last = transactions.last?.token, let data = try? NSKeyedArchiver.archivedData(withRootObject: last, requiringSecureCoding: true) {
            defaults.set(data, forKey: key)
        }
    }

    /// 앱이 활성화될 때: 삭제 유예 확인, 휴지통 정리, 알림 재계산.
    func didBecomeActive() async {
        mergeExtensionChanges()
        Analytics.markInstall()
        Task { await Analytics.flush(gateway: ai.baseURL) }
        Task { await ai.refreshRemoteConfig() }
        await checkDeletion()
        await purchases.refreshEntitlement()
        try? trash.purge()
        TemporaryFiles.purge()
        await notifications.reschedule()
    }

    @ObservationIgnored private(set) var ai: AIService!
    @ObservationIgnored private(set) var sharing: ShareService!
    let sync: SyncMonitor
    /// 공유 초대 수락 결과 안내.
    var shareAcceptanceMessage: String?

    var permissions: WritePermissionChecking {
        deletionDueDate == nil ? basePermissions : ReadOnlyPermissions()
    }

    var context: NSManagedObjectContext { persistence.viewContext }
    var account: AccountSettingsRepository { AccountSettingsRepository(context: context, store: persistence.privateStore) }
    var pets: PetRepository { PetRepository(context: context, permissions: permissions) }
    var entries: EntryRepository { EntryRepository(context: context, permissions: permissions) }
    var medications: MedicationRepository { MedicationRepository(context: context, permissions: permissions) }
    var doses: DoseRepository { DoseRepository(context: context, permissions: permissions) }
    var trash: TrashRepository { TrashRepository(context: context) }
    var appointments: AppointmentRepository { AppointmentRepository(context: context, permissions: permissions) }
    var providers: ProviderRepository { ProviderRepository(context: context, permissions: permissions) }
    var reminders: ReminderRepository { ReminderRepository(context: context, permissions: permissions) }
    var attachments: AttachmentRepository { AttachmentRepository(context: context, permissions: permissions) }
    var tags: TagRepository { TagRepository(context: context, permissions: permissions) }

    func canWrite(_ object: NSManagedObject) -> Bool { permissions.canWrite(object) }

    // MARK: - 전체 삭제

    func requestDeletion() throws {
        try account.requestDeletion()
        deletionDueDate = try account.deletionDueDate()
    }

    func cancelDeletion() throws {
        try account.cancelDeletion()
        deletionDueDate = nil
    }

    /// 유예가 끝났으면 실제로 지운다. 오프라인이면 로컬부터 지우고 iCloud는 다음 연결 때 지워지도록 다시 시도한다.
    func checkDeletion() async {
        if settings.appAccountToken == nil { settings.appAccountToken = try? account.current().appAccountToken }
        deletionDueDate = try? account.deletionDueDate()
        guard let due = deletionDueDate, Date() >= due else { return }
        do {
            try await DataDeletionService.execute(env: self)
        } catch {
            // 다음 실행 때 다시 시도한다. 유예 상태(읽기 전용)는 유지된다.
        }
    }

    /// 초대 링크로 실행됐을 때 (FR-ONB-08). 온보딩 중이면 소개를 건너뛰고 바로 기록 화면으로 간다.
    func acceptShare(_ metadata: CKShare.Metadata) async {
        do {
            try await sharing.accept(metadata)
            Analytics.track(.shareAccepted)
            let title = metadata.share[CKShare.SystemFieldKey.title] as? String ?? ""
            shareAcceptanceMessage = String(localized: "\(title) 공유에 참여했어요. 잠시 후 기록이 보여요.")
            if settings.onboardingStep != .done {
                settings.onboardingStep = .done
            }
        } catch {
            shareAcceptanceMessage = String(localized: "공유에 참여하지 못했어요. 초대받은 iCloud 계정인지 확인해 주세요.")
        }
    }

    /// 삭제 후 기기 설정을 처음 상태로.
    func resetLocalState() {
        deletionDueDate = nil
        settings.onboardingStep = .intro
        settings.onboardingPetID = nil
        settings.selectedPetID = nil
        settings.caregiverName = ""
        settings.analyticsEnabled = false
        settings.aiConsentVersion = 0
        settings.appAccountToken = nil
    }

    static func live() -> AppEnvironment {
        let info = Bundle.main.infoDictionary ?? [:]
        let appGroup = info["KkoriAppGroup"] as? String ?? ""
        let containerID = info["KkoriCloudKitContainer"] as? String ?? ""
        let defaults = UserDefaults(suiteName: appGroup) ?? .standard
        let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appending(path: "Store", directoryHint: .isDirectory)
            ?? URL.applicationSupportDirectory.appending(path: "Store", directoryHint: .isDirectory)
        // iCloud에 로그인되어 있지 않으면 같은 파일을 로컬 전용으로 연다. 나중에 로그인하면 다음 실행부터 동기화된다.
        let iCloudAvailable = FileManager.default.ubiquityIdentityToken != nil
        let mode: PersistenceController.Mode = iCloudAvailable && !containerID.isEmpty
            ? .cloudKit(containerIdentifier: containerID, directory: directory)
            : .local(directory: directory)
        let env = AppEnvironment(persistence: PersistenceController(mode: mode), settings: AppSettings(defaults: defaults), iCloudAvailable: iCloudAvailable)
        // 앱 프로세스에서 실행되는 App Intent는 앱의 저장소를 그대로 쓴다.
        let persistence = env.persistence
        SharedStore.controllerProvider = { persistence }
        return env
    }

    static func preview(onboarded: Bool = true) -> AppEnvironment {
        let defaults = UserDefaults(suiteName: "preview.\(UUID().uuidString)")!
        let settings = AppSettings(defaults: defaults)
        settings.onboardingStep = onboarded ? .done : .intro
        settings.caregiverName = "엄마"
        let env = AppEnvironment(persistence: PersistenceController(mode: .inMemory), settings: settings, iCloudAvailable: false)
        if onboarded { PreviewData.populate(env) }
        return env
    }
}
