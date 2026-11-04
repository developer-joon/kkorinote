import Observation
#if canImport(UserMessagingPlatform)
import UserMessagingPlatform
#endif

/// 유럽(EEA)·영국·스위스 광고 동의 (ADR-0007). Google UMP SDK가 지역을 판단해 필요한 사용자에게만 동의 화면을 띄운다.
/// SDK가 없으면 동의가 필요 없는 것으로 본다(광고 SDK도 없으므로 배너가 나오지 않는다).
@Observable
final class AdConsent {
    /// 광고를 요청해도 되는지. 동의 정보를 확인하기 전에는 false.
    private(set) var canRequestAds = false
    /// 설정에 "광고 개인정보 설정"을 보여야 하는지(동의를 바꾸거나 철회하는 입구).
    private(set) var privacyOptionsRequired = false

    /// 실행마다 한 번 동의 정보를 갱신하고, 필요하면 동의 화면을 띄운다.
    func gather() async {
        #if canImport(UserMessagingPlatform)
        let parameters = RequestParameters()
        #if DEBUG
        // 실기기 시험: 스킴 실행 인자에 -KkoriUMPDebugEEA 를 넣으면 유럽 사용자처럼 동작한다(시뮬레이터는 기본이 테스트 기기).
        if ProcessInfo.processInfo.arguments.contains("-KkoriUMPDebugEEA") {
            let debugSettings = DebugSettings()
            debugSettings.geography = .EEA
            parameters.debugSettings = debugSettings
        }
        #endif
        await withCheckedContinuation { continuation in
            ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { _ in continuation.resume() }
        }
        // 오류가 나도 SDK는 지난 실행의 동의 상태로 판단하므로 canRequestAds를 그대로 읽는다.
        try? await ConsentForm.loadAndPresentIfRequired(from: nil)
        update()
        #else
        canRequestAds = true
        #endif
    }

    func presentPrivacyOptions() async {
        #if canImport(UserMessagingPlatform)
        try? await ConsentForm.presentPrivacyOptionsForm(from: nil)
        update()
        #endif
    }

    #if canImport(UserMessagingPlatform)
    private func update() {
        canRequestAds = ConsentInformation.shared.canRequestAds
        privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }
    #endif
}
