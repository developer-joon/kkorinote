import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence
import Observation
import UserNotifications

/// 로컬 알림 계획·등록·액션 처리 (FR-NTF-01~10, FR-MED-06/07).
///
/// 매번 앞으로의 알림 전체를 다시 계산하고 가까운 60개만 등록한다(64개 한도).
/// 시각은 절대 시간 간격 트리거로 등록해 기기 시간대가 바뀌어도 반려동물 거주 시간대 기준이 유지된다.
@Observable
final class NotificationService: NSObject {
    enum Category {
        static let dose = "DOSE"
        static let general = "GENERAL"
    }

    enum Action {
        static let complete = "DOSE_COMPLETE"
        static let snooze = "DOSE_SNOOZE_10"
        static let snooze30 = "DOSE_SNOOZE_30"
        static let snooze60 = "DOSE_SNOOZE_60"
        static let skip = "DOSE_SKIP"
    }

    enum InfoKey {
        static let eventID = "eventID"
        static let scheduleID = "scheduleID"
        static let scheduledAt = "scheduledAt"
        static let medicationID = "medicationID"
        static let route = "route"
    }

    static let managedPrefixes = ["dose.", "vac.", "refill.", "appt.", "rem."]
    static let snoozePrefix = "snooze."
    static let doseHorizonDays = 30

    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    /// 알림을 탭해 열 화면.
    var pendingRoute: DeepLink?

    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private unowned let env: AppEnvironment
    @ObservationIgnored private var rescheduleTask: Task<Void, Never>?

    init(env: AppEnvironment) {
        self.env = env
        super.init()
        center.delegate = self
        registerCategories()
    }

    private func registerCategories() {
        let complete = UNNotificationAction(identifier: Action.complete, title: String(localized: "투약 완료"), options: [])
        let snooze = UNNotificationAction(identifier: Action.snooze, title: String(localized: "10분 후 다시"), options: [])
        let snooze30 = UNNotificationAction(identifier: Action.snooze30, title: String(localized: "30분 후 다시"), options: [])
        let snooze60 = UNNotificationAction(identifier: Action.snooze60, title: String(localized: "1시간 후 다시"), options: [])
        let skip = UNNotificationAction(identifier: Action.skip, title: String(localized: "건너뜀"), options: [])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Category.dose, actions: [complete, snooze, snooze30, snooze60, skip], intentIdentifiers: []),
            UNNotificationCategory(identifier: Category.general, actions: [], intentIdentifiers: []),
        ])
    }

    func refreshAuthorization() async {
        authorization = await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        Analytics.track(granted ? .notificationPermissionGranted : .notificationPermissionDenied)
        await refreshAuthorization()
        if granted { scheduleSoon() }
        return granted
    }

    /// 저장·동기화가 몰릴 때를 위해 잠깐 모았다가 한 번에 다시 등록한다.
    func scheduleSoon() {
        rescheduleTask?.cancel()
        rescheduleTask = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            await reschedule()
        }
    }

    func reschedule(now: Date = Date()) async {
        await refreshAuthorization()
        let plan = (try? buildPlan(now: now)) ?? []
        let pending = await center.pendingNotificationRequests()
        let snoozed = pending.filter { $0.identifier.hasPrefix(Self.snoozePrefix) }
        let selected = NotificationPlanner.select(plan, now: now, limit: max(NotificationPlanner.defaultLimit - snoozed.count, 0))

        let managed = pending.map(\.identifier).filter { id in Self.managedPrefixes.contains { id.hasPrefix($0) } }
        center.removePendingNotificationRequests(withIdentifiers: managed)
        guard authorization == .authorized || authorization == .provisional || authorization == .ephemeral else { return }
        for planned in selected {
            try? await center.add(request(for: planned, now: now))
        }
        await removeDeliveredForRecordedDoses()
    }

    // MARK: - Plan

    func buildPlan(now: Date) throws -> [PlannedNotification] {
        var plan: [PlannedNotification] = []
        let horizon = DateInterval(start: now, duration: Double(Self.doseHorizonDays) * 86_400)
        let agenda = DoseAgenda(context: env.context)
        for entry in try agenda.entries(petIDs: nil, in: horizon, now: now) where entry.item.state == .pending {
            guard let schedule = entry.medication.activeSchedules.first(where: { $0.id == entry.item.scheduleID }),
                  let medicationID = entry.medication.id else { continue }
            let petName = entry.pet?.displayName ?? ""
            for offset in schedule.reminderOffsetMinutes {
                let fireDate = entry.item.scheduledAt.addingTimeInterval(-Double(offset) * 60)
                guard fireDate > now else { continue }
                let title = offset == 0
                    ? String(localized: "\(petName) 투약 시간이에요")
                    : String(localized: "\(petName) 투약 \(Self.offsetText(offset)) 전이에요")
                let body = env.settings.showMedicationNamesInNotifications
                    ? "\(entry.medication.name ?? "") \(entry.medication.doseDescription)"
                    : String(localized: "알림을 눌러 확인하세요")
                plan.append(PlannedNotification(
                    id: "dose.\(entry.item.eventID.uuidString).\(offset)", fireDate: fireDate, kind: .dose,
                    title: title, body: body, targetID: medicationID, timeSensitive: offset == 0,
                    userInfo: [
                        InfoKey.eventID: entry.item.eventID.uuidString,
                        InfoKey.scheduleID: entry.item.scheduleID.uuidString,
                        InfoKey.scheduledAt: String(entry.item.scheduledAt.timeIntervalSince1970),
                        InfoKey.medicationID: medicationID.uuidString,
                        InfoKey.route: "medication",
                    ]))
            }
        }
        plan += try vaccinationPlan(now: now)
        if env.entitlement == .pro {
            plan += try refillPlan(now: now, agenda: agenda)
        }
        plan += try extraPlanners.flatMap { try $0(now) }
        return plan.filter { !mutedTargets(now: now).contains($0.targetID) }
    }

    /// 이 기기에서 알림을 끈 반려동물에 속한 대상(약·접종 기록·예약·일정) ID.
    private func mutedTargets(now: Date) -> Set<UUID> {
        let muted = env.settings.mutedPetIDs
        guard !muted.isEmpty else { return [] }
        let pets = ((try? env.context.fetch(PetRepository.visiblePetsRequest())) ?? []).filter { $0.id.map(muted.contains) ?? false }
        var ids = Set<UUID>()
        for pet in pets {
            ids.formUnion((pet.medications ?? []).compactMap(\.id))
            ids.formUnion((pet.entries ?? []).compactMap(\.id))
            ids.formUnion((pet.appointments ?? []).compactMap(\.id))
            ids.formUnion((pet.reminders ?? []).compactMap(\.id))
        }
        return ids
    }

    /// 다른 기능(병원 예약, 자유 일정)이 알림을 더한다.
    @ObservationIgnored var extraPlanners: [(Date) throws -> [PlannedNotification]] = []

    private func vaccinationPlan(now: Date) throws -> [PlannedNotification] {
        let entries = try env.context.fetch(EntryRepository.timelineRequest(petIDs: nil, kinds: [.vaccination]))
        var plan: [PlannedNotification] = []
        for item in VaccinationSchedule.upcoming(entries, limit: .max) {
            guard let entryID = item.entry.id else { continue }
            let petName = item.entry.pet?.displayName ?? ""
            for days in [7, 1] {
                guard let day = Calendar.current.date(byAdding: .day, value: -days, to: item.dueDate),
                      let fireDate = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day),
                      fireDate > now else { continue }
                plan.append(PlannedNotification(
                    id: "vac.\(entryID.uuidString).\(days)", fireDate: fireDate, kind: .vaccination,
                    title: String(localized: "\(petName) 예방접종 예정일이 다가와요"),
                    body: String(localized: "\(item.name) · \(item.dueDate.formatted(date: .abbreviated, time: .omitted))"),
                    targetID: entryID, userInfo: [InfoKey.route: "entry", InfoKey.eventID: entryID.uuidString]))
            }
        }
        return plan
    }

    /// 재고가 설정한 일수 이하로 떨어지는 날 아침 9시에 리필 알림 (FR-MED-08, Pro).
    private func refillPlan(now: Date, agenda: DoseAgenda) throws -> [PlannedNotification] {
        try agenda.activeMedications(petIDs: nil).compactMap { medication in
            guard medication.tracksStock, let id = medication.id,
                  let rule = medication.currentSchedule()?.decodedRule,
                  let remaining = DosePlanner.remainingDays(stock: medication.stockQuantity, doseAmount: medication.doseAmount,
                                                            dosesPerDay: DosePlanner.averageDosesPerDay(rule)) else { return nil }
            let daysUntilAlert = max(remaining - Int(medication.refillAlertDays), 0)
            let base = Calendar.current.date(byAdding: .day, value: daysUntilAlert, to: now) ?? now
            var fireDate = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: base) ?? base
            if fireDate <= now { fireDate = now.addingTimeInterval(60) }
            return PlannedNotification(
                id: "refill.\(id.uuidString)", fireDate: fireDate, kind: .refill,
                title: String(localized: "\(medication.pet?.displayName ?? "") 약이 곧 떨어져요"),
                body: String(localized: "약 \(remaining)일분 남았어요. 미리 준비해 주세요."),
                targetID: id, userInfo: [InfoKey.route: "medication", InfoKey.medicationID: id.uuidString])
        }
    }

    static func offsetText(_ minutes: Int) -> String {
        if minutes % 1440 == 0 { return String(localized: "\(minutes / 1440)일") }
        if minutes % 60 == 0 { return String(localized: "\(minutes / 60)시간") }
        return String(localized: "\(minutes)분")
    }

    private func request(for planned: PlannedNotification, now: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = planned.title
        content.body = planned.body
        content.sound = .default
        content.userInfo = planned.userInfo
        content.categoryIdentifier = planned.kind == .dose ? Category.dose : Category.general
        content.threadIdentifier = planned.kind.rawValue
        content.interruptionLevel = planned.timeSensitive ? .timeSensitive : .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(planned.fireDate.timeIntervalSince(now), 1), repeats: false)
        return UNNotificationRequest(identifier: planned.id, content: content, trigger: trigger)
    }

    /// 다른 돌봄자가 이미 완료한 투약 알림은 알림 센터에서 지운다 (FR-MED-07).
    private func removeDeliveredForRecordedDoses() async {
        let delivered = await center.deliveredNotifications()
        let doseIDs = delivered.compactMap { notification -> (String, UUID)? in
            guard let raw = notification.request.content.userInfo[InfoKey.eventID] as? String,
                  notification.request.content.categoryIdentifier == Category.dose,
                  let id = UUID(uuidString: raw) else { return nil }
            return (notification.request.identifier, id)
        }
        guard !doseIDs.isEmpty else { return }
        let request = CDDoseEvent.fetchRequest()
        request.predicate = NSPredicate(format: "id IN %@", doseIDs.map(\.1))
        let recorded = Set(((try? env.context.fetch(request)) ?? []).compactMap(\.id))
        center.removeDeliveredNotifications(withIdentifiers: doseIDs.filter { recorded.contains($0.1) }.map(\.0))
    }

    // MARK: - Actions

    /// 다시 알림에 필요한 내용(스레드 간 전달용).
    struct ContentSnapshot: Sendable {
        let title: String
        let body: String
        let categoryIdentifier: String
        let threadIdentifier: String
        let interruptionLevel: UNNotificationInterruptionLevel
    }

    private func handle(action: String, info: [String: String], content: ContentSnapshot) async {
        switch action {
        case Action.complete, Action.skip:
            recordDose(info: info, skip: action == Action.skip)
            await reschedule()
        case Action.snooze, Action.snooze30, Action.snooze60:
            guard let eventID = info[InfoKey.eventID] else { return }
            let minutes = action == Action.snooze60 ? 60 : (action == Action.snooze30 ? 30 : 10)
            let snoozed = UNMutableNotificationContent()
            snoozed.title = content.title
            snoozed.body = content.body
            snoozed.sound = .default
            snoozed.userInfo = info
            snoozed.categoryIdentifier = content.categoryIdentifier
            snoozed.threadIdentifier = content.threadIdentifier
            snoozed.interruptionLevel = content.interruptionLevel
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(minutes * 60), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: Self.snoozePrefix + eventID, content: snoozed, trigger: trigger))
        case UNNotificationDefaultActionIdentifier:
            if info[InfoKey.route] == "medication", let id = info[InfoKey.medicationID].flatMap(UUID.init(uuidString:)) {
                pendingRoute = .medication(id)
            } else if info[InfoKey.route] == "entry", let id = info[InfoKey.eventID].flatMap(UUID.init(uuidString:)) {
                pendingRoute = .entry(id)
            } else if info[InfoKey.route] == "appointment", let id = info[InfoKey.eventID].flatMap(UUID.init(uuidString:)) {
                pendingRoute = .appointment(id)
            }
        default:
            break
        }
    }

    private func recordDose(info: [String: String], skip: Bool) {
        guard let medicationID = info[InfoKey.medicationID].flatMap(UUID.init(uuidString:)),
              let scheduleID = info[InfoKey.scheduleID].flatMap(UUID.init(uuidString:)),
              let seconds = info[InfoKey.scheduledAt].flatMap(Double.init) else { return }
        let request = CDMedication.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", medicationID as CVarArg)
        guard let medication = try? env.context.fetch(request).first else { return }
        let scheduledAt = Date(timeIntervalSince1970: seconds)
        if skip {
            _ = try? env.doses.skip(medication: medication, scheduleID: scheduleID, scheduledAt: scheduledAt, at: Date(), by: env.settings.authorName, reason: nil)
        } else {
            _ = try? env.doses.complete(medication: medication, scheduleID: scheduleID, scheduledAt: scheduledAt, at: Date(), by: env.settings.authorName)
            Analytics.track(.doseCompletedFromNotification)
        }
        center.removePendingNotificationRequests(withIdentifiers: [Self.snoozePrefix + (info[InfoKey.eventID] ?? "")])
    }
}

extension NotificationService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        let content = response.notification.request.content
        let info = content.userInfo.reduce(into: [String: String]()) { result, pair in
            if let key = pair.key as? String, let value = pair.value as? String { result[key] = value }
        }
        let snapshot = ContentSnapshot(title: content.title, body: content.body, categoryIdentifier: content.categoryIdentifier,
                                       threadIdentifier: content.threadIdentifier, interruptionLevel: content.interruptionLevel)
        await handle(action: action, info: info, content: snapshot)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

/// 알림·위젯에서 여는 화면.
enum DeepLink: Hashable, Identifiable {
    case medication(UUID)
    case entry(UUID)
    case appointment(UUID)

    var id: Self { self }
}
