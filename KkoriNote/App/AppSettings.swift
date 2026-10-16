import Foundation
import KkoriDomain
import Observation

/// 기기별 사용자 설정. App Group 저장소를 써서 위젯과 공유한다.
/// 기록 데이터가 아니므로 iCloud로 동기화하지 않는다.
@Observable
final class AppSettings {
    enum Key {
        static let onboardingStep = "onboardingStep"
        static let onboardingPetID = "onboardingPetID"
        static let selectedPetID = "selectedPetID"
        static let caregiverName = "caregiverName"
        static let weightUnit = "weightUnit"
        static let analyticsEnabled = "analyticsEnabled"
        static let showMedicationNames = "showMedicationNamesInNotifications"
        static let appLockEnabled = "appLockEnabled"
        static let keepOriginalPhotos = "keepOriginalPhotos"
        static let aiConsentVersion = "aiConsentVersion"
        static let appAccountToken = "appAccountToken"
        static let cachedEntitlement = "cachedEntitlement"
        static let adsRemotelyEnabled = "adsRemotelyEnabled"
        static let mutedPetIDs = "mutedPetIDs"
        static let theme = "theme"
        static let firstWeekday = "firstWeekday"
    }

    @ObservationIgnored let defaults: UserDefaults

    var onboardingStep: OnboardingStep { didSet { defaults.set(onboardingStep.rawValue, forKey: Key.onboardingStep) } }
    var onboardingPetID: UUID? { didSet { defaults.set(onboardingPetID?.uuidString, forKey: Key.onboardingPetID) } }
    /// nil = 전체 반려동물.
    var selectedPetID: UUID? { didSet { defaults.set(selectedPetID?.uuidString, forKey: Key.selectedPetID) } }
    /// 기록 작성자로 표시할 내 이름. 공동 돌봄자에게 보인다.
    var caregiverName: String { didSet { defaults.set(caregiverName, forKey: Key.caregiverName) } }
    var weightUnit: WeightUnit { didSet { defaults.set(weightUnit.rawValue, forKey: Key.weightUnit) } }
    var analyticsEnabled: Bool {
        didSet {
            defaults.set(analyticsEnabled, forKey: Key.analyticsEnabled)
            if !analyticsEnabled { Analytics.clear() }
        }
    }
    var showMedicationNamesInNotifications: Bool { didSet { defaults.set(showMedicationNamesInNotifications, forKey: Key.showMedicationNames) } }
    var appLockEnabled: Bool { didSet { defaults.set(appLockEnabled, forKey: Key.appLockEnabled) } }
    /// 첨부 사진을 줄이지 않고 원본으로 보관 (FR-ATT-02).
    var keepOriginalPhotos: Bool { didSet { defaults.set(keepOriginalPhotos, forKey: Key.keepOriginalPhotos) } }
    /// AI 데이터 전송 동의 버전. 0 = 동의 안 함 (FR-AI-05).
    var aiConsentVersion: Int { didSet { defaults.set(aiConsentVersion, forKey: Key.aiConsentVersion) } }
    /// StoreKit·AI 게이트웨이 연결용 무작위 식별자 (ADR-0003). iCloud 계정 설정에서 받아 와 캐시한다.
    var appAccountToken: UUID? { didSet { defaults.set(appAccountToken?.uuidString, forKey: Key.appAccountToken) } }
    /// 마지막으로 확인한 구독 상태. 실제 판단은 항상 StoreKit이 다시 한다.
    var cachedEntitlement: Entitlement { didSet { defaults.set(cachedEntitlement.rawValue, forKey: Key.cachedEntitlement) } }
    /// 원격 설정으로 광고 전체 끄기 (FR-ADS-05). 원격 설정 응답이 없으면 마지막 값을 쓴다.
    var adsRemotelyEnabled: Bool { didSet { defaults.set(adsRemotelyEnabled, forKey: Key.adsRemotelyEnabled) } }
    /// 이 기기에서 알림을 받지 않을 반려동물 (FR-NTF-10). 공동 돌봄자마다 각자 정한다.
    /// 테마 (FR-SET-01): system / light / dark.
    var theme: String { didSet { defaults.set(theme, forKey: Key.theme) } }
    /// 주 시작 요일: 0 = 지역 설정, 1 = 일요일, 2 = 월요일.
    var firstWeekday: Int { didSet { defaults.set(firstWeekday, forKey: Key.firstWeekday) } }
    var mutedPetIDs: Set<UUID> { didSet { defaults.set(mutedPetIDs.map(\.uuidString), forKey: Key.mutedPetIDs) } }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        onboardingStep = OnboardingStep(rawValue: defaults.integer(forKey: Key.onboardingStep)) ?? .intro
        onboardingPetID = defaults.string(forKey: Key.onboardingPetID).flatMap(UUID.init(uuidString:))
        selectedPetID = defaults.string(forKey: Key.selectedPetID).flatMap(UUID.init(uuidString:))
        caregiverName = defaults.string(forKey: Key.caregiverName) ?? ""
        weightUnit = defaults.string(forKey: Key.weightUnit).flatMap(WeightUnit.init(rawValue:))
            ?? (Locale.current.measurementSystem == .us ? .lb : .kg)
        analyticsEnabled = defaults.object(forKey: Key.analyticsEnabled) as? Bool ?? false
        showMedicationNamesInNotifications = defaults.bool(forKey: Key.showMedicationNames)
        appLockEnabled = defaults.bool(forKey: Key.appLockEnabled)
        keepOriginalPhotos = defaults.bool(forKey: Key.keepOriginalPhotos)
        aiConsentVersion = defaults.integer(forKey: Key.aiConsentVersion)
        appAccountToken = defaults.string(forKey: Key.appAccountToken).flatMap(UUID.init(uuidString:))
        cachedEntitlement = defaults.string(forKey: Key.cachedEntitlement).flatMap(Entitlement.init(rawValue:)) ?? .free
        adsRemotelyEnabled = defaults.object(forKey: Key.adsRemotelyEnabled) as? Bool ?? true
        theme = defaults.string(forKey: Key.theme) ?? "system"
        firstWeekday = defaults.integer(forKey: Key.firstWeekday)
        mutedPetIDs = Set((defaults.stringArray(forKey: Key.mutedPetIDs) ?? []).compactMap(UUID.init(uuidString:)))
    }

    /// 기록에 남길 작성자 이름. 비어 있으면 nil(작성자 미표시).
    var authorName: String? {
        let trimmed = caregiverName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// 온보딩 단계. 앱을 껐다 켜면 저장된 단계부터 다시 시작한다 (FR-ONB-04).
enum OnboardingStep: Int, CaseIterable {
    case intro = 0
    case privacy
    case petBasics
    case petPhoto
    case petDetails
    case consent
    case done
}
