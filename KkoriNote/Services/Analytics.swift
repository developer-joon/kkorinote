import Foundation
import KkoriDomain

/// 익명 사용 통계 (EVENT_TAXONOMY.md). 사용자·기기 식별자 없이 "이벤트별 하루 횟수"만 모아 하루 한 번 보낸다.
/// 반려동물 이름, 약 이름, 메모 원문, 기록 내용은 절대 넣지 않는다. 사용자가 동의한 경우에만 보낸다.
/// D1/D7/D30 유지율은 App Store Connect 앱 분석으로 본다(코호트 식별자를 만들지 않기 위해).
enum Analytics {
    enum Event: String, CaseIterable {
        case onboardingStarted = "onboarding_started"
        case onboardingCompleted = "onboarding_completed"
        case petCreated = "pet_created"
        case firstEntryCreated = "first_entry_created"
        case firstEntryWithin2Min = "first_entry_within_2min"
        case entryCreated = "entry_created"
        case quickLogUsed = "quicklog_used"
        case doseCompleted = "dose_completed"
        case doseCompletedFromNotification = "dose_completed_from_notification"
        case notificationPermissionGranted = "notification_permission_granted"
        case notificationPermissionDenied = "notification_permission_denied"
        case shareInviteStarted = "share_invite_started"
        case shareAccepted = "share_accepted"
        case reportPDFGenerated = "report_pdf_generated"
        case csvExported = "csv_exported"
        case fullExport = "full_export"
        case deletionRequested = "deletion_requested"
        case paywallShown = "paywall_shown"
        case purchaseCompleted = "purchase_completed"
        case purchasePending = "purchase_pending"
        case purchaseRestored = "purchase_restored"
        case aiRequested = "ai_requested"
        case aiFailed = "ai_failed"
        case syncError = "sync_error"
        case adShown = "ad_shown"
    }

    private static let countsKey = "analyticsCounts"
    private static let installKey = "analyticsInstallDate"
    private static let firstEntryKey = "analyticsFirstEntry"

    static func track(_ event: Event) {
        let defaults = SharedStore.defaults
        guard defaults.bool(forKey: AppSettings.Key.analyticsEnabled) else { return }
        let day = LocalDate(Date(), in: .current).isoString
        var counts = defaults.dictionary(forKey: countsKey) as? [String: [String: Int]] ?? [:]
        counts[day, default: [:]][event.rawValue, default: 0] += 1
        defaults.set(counts, forKey: countsKey)
    }

    /// 첫 기록까지의 시간(2분 목표, PRD §8)은 구간 이벤트로만 남긴다.
    static func trackEntryCreated() {
        track(.entryCreated)
        let defaults = SharedStore.defaults
        if defaults.object(forKey: installKey) == nil { defaults.set(Date(), forKey: installKey) }
        guard !defaults.bool(forKey: firstEntryKey) else { return }
        defaults.set(true, forKey: firstEntryKey)
        track(.firstEntryCreated)
        if let install = defaults.object(forKey: installKey) as? Date, Date().timeIntervalSince(install) <= 120 {
            track(.firstEntryWithin2Min)
        }
    }

    static func markInstall() {
        let defaults = SharedStore.defaults
        if defaults.object(forKey: installKey) == nil { defaults.set(Date(), forKey: installKey) }
    }

    /// 오늘 이전 날짜의 집계를 보내고 지운다. 실패하면 다음에 다시 보낸다(최대 30일 보관).
    static func flush(gateway: URL?) async {
        let defaults = SharedStore.defaults
        var counts = defaults.dictionary(forKey: countsKey) as? [String: [String: Int]] ?? [:]
        let today = LocalDate(Date(), in: .current).isoString
        let cutoff = LocalDate(Date().addingTimeInterval(-30 * 86_400), in: .current).isoString
        counts = counts.filter { $0.key >= cutoff }
        guard defaults.bool(forKey: AppSettings.Key.analyticsEnabled), let gateway else {
            defaults.set(counts, forKey: countsKey)
            return
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        for (day, events) in counts where day < today {
            var request = URLRequest(url: gateway.appending(path: "v1/events"))
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: ["day": day, "appVersion": version, "counts": events])
            if let (_, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 204 {
                counts[day] = nil
            }
        }
        defaults.set(counts, forKey: countsKey)
    }

    /// 동의를 끄면 쌓인 집계를 바로 지운다.
    static func clear() {
        SharedStore.defaults.removeObject(forKey: countsKey)
    }
}
