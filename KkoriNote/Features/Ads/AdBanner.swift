import KkoriDomain
import SwiftUI
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

/// 비민감 화면 제한 배너 (ADR-0004, FR-ADS-01~06).
/// - 광고 제거를 구매하지 않은 사용자에게만, 허용된 화면(설정 메인·반려동물 목록)에만 보인다.
/// - 앱 데이터를 광고 SDK에 넘기지 않고 비개인화 요청만 한다. ATT를 요청하지 않는다.
/// - 유럽·영국·스위스 사용자는 동의 결과가 광고를 허용할 때만 요청한다(AdConsent).
/// - 로드에 실패하거나 SDK·광고 단위가 없으면 자리가 접힌다.
/// Google Mobile Ads SDK는 SPM 패키지로 들어 있다. Info.plist에 광고 단위(`KkoriAdUnits`)가 없으면 아무것도 표시하지 않는다.
struct AdBanner: View {
    enum Placement: String {
        case settings, petList
    }

    let placement: Placement
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        if env.adsAllowed, env.adConsent.canRequestAds, let unitID = Self.unitID(for: placement) {
            BannerContainer(unitID: unitID)
        }
    }

    /// Info.plist `KkoriAdUnits` = { settings: ..., petList: ... }.
    /// Debug 빌드는 실제 광고를 누르지 않도록 Google 테스트 배너를 쓴다.
    static func unitID(for placement: Placement) -> String? {
        let units = Bundle.main.object(forInfoDictionaryKey: "KkoriAdUnits") as? [String: String]
        guard let unitID = units?[placement.rawValue], !unitID.isEmpty else { return nil }
        #if DEBUG
        return "ca-app-pub-3940256099942544/2435281174"
        #else
        return unitID
        #endif
    }
}

/// 광고 SDK 시작. 광고를 보여주지 않는 사용자는 SDK를 시작하지 않는다.
enum AdSDK {
    private static var started = false

    static func startIfNeeded() {
        #if canImport(GoogleMobileAds)
        guard !started else { return }
        started = true
        // 요청 설정은 시작 전에 정한다. 맞춤 광고를 끈다 (FR-ADS-03).
        MobileAds.shared.requestConfiguration.publisherPrivacyPersonalizationState = .disabled
        MobileAds.shared.start()
        #endif
    }
}

#if canImport(GoogleMobileAds)
private struct BannerContainer: View {
    let unitID: String
    @State private var loaded = false
    private let adSize = largeAnchoredAdaptiveBanner(width: 320)

    var body: some View {
        GoogleBanner(unitID: unitID, adSize: adSize, loaded: $loaded)
            .frame(height: loaded ? adSize.size.height : 0)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("광고")
    }
}

private struct GoogleBanner: UIViewRepresentable {
    let unitID: String
    let adSize: AdSize
    @Binding var loaded: Bool

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: adSize)
        banner.adUnitID = unitID
        banner.delegate = context.coordinator
        let request = Request()
        // 비개인화 광고만 요청한다.
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]
        request.register(extras)
        banner.load(request)
        return banner
    }

    func updateUIView(_ view: BannerView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(loaded: $loaded) }

    final class Coordinator: NSObject, BannerViewDelegate {
        @Binding var loaded: Bool
        init(loaded: Binding<Bool>) { _loaded = loaded }
        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            loaded = true
            Analytics.track(.adShown)
        }
        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) { loaded = false }
    }
}
#else
private struct BannerContainer: View {
    let unitID: String
    var body: some View { EmptyView() }
}
#endif
