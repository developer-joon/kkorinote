import KkoriDomain
import SwiftUI
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

/// 비민감 화면 제한 배너 (ADR-0004, FR-ADS-01~06).
/// - 무료 사용자에게만, 허용된 화면(설정 메인·반려동물 목록)에만 보인다.
/// - 앱 데이터를 광고 SDK에 넘기지 않고 비개인화 요청만 한다. ATT를 요청하지 않는다.
/// - 로드에 실패하거나 SDK·광고 단위가 없으면 자리가 접힌다.
/// Google Mobile Ads SDK는 AdMob 계정 생성 후 SPM으로 추가한다(소유자 작업). 추가 전에는 아무것도 표시하지 않는다.
struct AdBanner: View {
    enum Placement: String {
        case settings, petList
    }

    let placement: Placement
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        if shouldShow, let unitID = Self.unitID(for: placement) {
            BannerContainer(unitID: unitID)
        }
    }

    private var shouldShow: Bool {
        env.entitlement != .pro && env.settings.adsRemotelyEnabled && env.deletionDueDate == nil
    }

    /// Info.plist `KkoriAdUnits` = { settings: ..., petList: ... }.
    static func unitID(for placement: Placement) -> String? {
        let units = Bundle.main.object(forInfoDictionaryKey: "KkoriAdUnits") as? [String: String]
        return units?[placement.rawValue].flatMap { $0.isEmpty ? nil : $0 }
    }
}

#if canImport(GoogleMobileAds)
private struct BannerContainer: View {
    let unitID: String
    @State private var loaded = false

    var body: some View {
        GoogleBanner(unitID: unitID, loaded: $loaded)
            .frame(height: loaded ? 50 : 0)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("광고")
    }
}

private struct GoogleBanner: UIViewRepresentable {
    let unitID: String
    @Binding var loaded: Bool

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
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
