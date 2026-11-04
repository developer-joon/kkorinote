import Foundation

/// 선택 게이트웨이(ADR-0007): 익명 통계 수신과 광고 원격 끄기. URL이 비어 있으면 둘 다 쓰지 않는다.
enum RemoteConfig {
    /// Info.plist의 KkoriAIGatewayURL.
    static var baseURL: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "KkoriAIGatewayURL") as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    /// 광고 전체 끄기 (FR-ADS-05). 실패하면 마지막 값을 유지한다.
    static func refresh(settings: AppSettings) async {
        guard let baseURL else { return }
        struct Response: Decodable { let ads: Bool }
        guard let (data, response) = try? await URLSession.shared.data(from: baseURL.appending(path: "v1/config")),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let config = try? JSONDecoder().decode(Response.self, from: data) else { return }
        settings.adsRemotelyEnabled = config.ads
    }
}
