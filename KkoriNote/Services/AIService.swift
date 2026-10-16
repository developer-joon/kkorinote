import CryptoKit
import Foundation
import KkoriDomain
import Observation

/// AI 게이트웨이 클라이언트 (ADR-0005). 앱에는 API 키가 없고, 게이트웨이가 인증·크레딧·공급자 호출을 맡는다.
/// AI가 실패해도 앱 기능은 그대로 동작해야 한다 (NFR-11).
@Observable
final class AIService {
    enum Feature: String, Codable, Sendable {
        case periodSummary = "period_summary"
        case vetQuestions = "vet_questions"
        case missingInfo = "missing_info"
        case structureNote = "structure_note"
    }

    enum Tier: String, Codable, Sendable, CaseIterable {
        case standard, advanced
        var credits: Int { self == .standard ? 1 : 3 }
    }

    enum AIError: Error, Equatable {
        case notConfigured
        case notEntitled
        case insufficientCredits(resetsAt: Date?)
        case dailyLimit
        case disabled
        case timeout
        case refused
        case offline
        case server

        var message: String {
            switch self {
            case .notConfigured, .disabled: String(localized: "지금은 AI 기능을 쓸 수 없어요. 대신 기본 요약을 보여드려요.")
            case .notEntitled: String(localized: "Pro 구독을 확인하지 못했어요. 구매 복원을 시도해 주세요.")
            case .insufficientCredits(let resetsAt):
                resetsAt.map { String(localized: "이번 달 AI 횟수를 다 썼어요. \($0.formatted(date: .abbreviated, time: .omitted))에 다시 채워져요.") }
                    ?? String(localized: "이번 달 AI 횟수를 다 썼어요.")
            case .dailyLimit: String(localized: "오늘 AI 사용 한도에 도달했어요. 내일 다시 시도해 주세요.")
            case .timeout: String(localized: "응답이 늦어 중단했어요. 횟수는 차감되지 않았어요.")
            case .refused: String(localized: "이 요청은 AI가 처리하지 않았어요. 횟수는 차감되지 않았어요.")
            case .offline: String(localized: "인터넷에 연결되면 AI 기능을 쓸 수 있어요.")
            case .server: String(localized: "AI 서버에 문제가 생겼어요. 횟수는 차감되지 않았어요.")
            }
        }
    }

    struct Context: Encodable, Sendable {
        var species: String
        var ageText: String?
        var weightText: String?
        var periodStart: String
        var periodEnd: String
        var records: [String]
        var gaps: [String]?
    }

    struct Candidate: Decodable, Hashable, Sendable {
        let kind: String
        let date: String
        let time: String
        let summary: String
        let value: Double
        let unit: String
    }

    struct Response: Decodable, Sendable {
        let text: String
        let candidates: [Candidate]?
        let model: String
        let promptVersion: String
        let creditsRemaining: Int
        let creditsResetAt: Date?
        let cached: Bool
        let safetyNotice: Bool
    }

    struct Credits: Decodable, Sendable {
        let remaining: Int
        let monthly: Int
        let resetsAt: Date?
        let enabled: Bool
    }

    static let consentVersion = 1

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let session: URLSession
    private(set) var credits: Credits?

    init(settings: AppSettings) {
        self.settings = settings
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 35
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    /// Info.plist의 KkoriAIGatewayURL. 비어 있으면 AI 기능을 숨긴다.
    var baseURL: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "KkoriAIGatewayURL") as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    var isConfigured: Bool { baseURL != nil && remoteAIEnabled }
    var hasConsent: Bool { settings.aiConsentVersion >= Self.consentVersion }

    func giveConsent() { settings.aiConsentVersion = Self.consentVersion }
    func withdrawConsent() { settings.aiConsentVersion = 0 }

    func refreshCredits() async {
        guard let baseURL, let token = settings.appAccountToken else { return }
        var request = URLRequest(url: baseURL.appending(path: "v1/credits"))
        request.setValue("Bearer \(token.uuidString)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await session.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return }
        credits = try? Self.decoder.decode(Credits.self, from: data)
    }

    /// 동의·구독 확인은 호출자가 먼저 한다. requestId가 같으면 서버가 같은 결과를 돌려준다(중복 차감 방지).
    func run(feature: Feature, tier: Tier, context: Context, note: String? = nil, locale: String,
             transactionID: UInt64?, requestID: UUID) async throws(AIError) -> Response {
        guard let baseURL, let token = settings.appAccountToken else { throw .notConfigured }
        guard hasConsent else { throw .notEntitled }
        guard let transactionID else { throw .notEntitled }
        var request = URLRequest(url: baseURL.appending(path: "v1/ai"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token.uuidString)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        struct Body: Encodable {
            let feature: Feature
            let tier: Tier
            let locale: String
            let requestId: String
            let transactionId: String
            let context: Context
            let note: String?
        }
        request.httpBody = try? JSONEncoder().encode(Body(
            feature: feature, tier: tier, locale: locale == "ko" ? "ko" : "en", requestId: requestID.uuidString.lowercased(),
            transactionId: String(transactionID), context: context, note: note))

        let data: Data
        let status: Int
        do {
            let (body, response) = try await session.data(for: request)
            data = body
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch let error as URLError {
            throw error.code == .timedOut ? .timeout : (error.code == .notConnectedToInternet ? .offline : .server)
        } catch {
            throw .server
        }
        Analytics.track(status == 200 ? .aiRequested : .aiFailed)
        if status == 200, let decoded = try? Self.decoder.decode(Response.self, from: data) {
            credits = Credits(remaining: decoded.creditsRemaining, monthly: credits?.monthly ?? 30, resetsAt: decoded.creditsResetAt, enabled: true)
            return decoded
        }
        struct ErrorBody: Decodable { let error: String; let resetsAt: Date? }
        let errorBody = try? Self.decoder.decode(ErrorBody.self, from: data)
        switch (status, errorBody?.error) {
        case (403, _): throw .notEntitled
        case (429, "insufficient_credits"): throw .insufficientCredits(resetsAt: errorBody?.resetsAt)
        case (429, _): throw .dailyLimit
        case (503, "disabled"), (503, "budget_exhausted"): throw .disabled
        case (504, _): throw .timeout
        case (422, _): throw .refused
        default: throw .server
        }
    }

    /// 원격 설정 (FR-ADS-05, FR-AI-09). 실패하면 마지막 값을 유지한다.
    func refreshRemoteConfig() async {
        guard let baseURL else { return }
        struct RemoteConfig: Decodable { let ads: Bool; let ai: Bool }
        guard let (data, response) = try? await session.data(from: baseURL.appending(path: "v1/config")),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let config = try? JSONDecoder().decode(RemoteConfig.self, from: data) else { return }
        settings.adsRemotelyEnabled = config.ads
        remoteAIEnabled = config.ai
    }

    /// 서버에서 AI를 끈 경우 진입점을 숨긴다.
    private(set) var remoteAIEnabled = true

    /// 서버에 남은 AI 사용 원장 삭제 (FR-SET-06). 실패해도 삭제 흐름을 막지 않는다.
    func deleteServerData() async {
        guard let baseURL, let token = settings.appAccountToken else { return }
        var request = URLRequest(url: baseURL.appending(path: "v1/account"))
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token.uuidString)", forHTTPHeaderField: "Authorization")
        _ = try? await session.data(for: request)
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601WithFractions
        return decoder
    }()
}

extension JSONDecoder.DateDecodingStrategy {
    /// 서버는 밀리초가 붙은 ISO 8601을 보낸다.
    static let iso8601WithFractions = custom { decoder in
        let value = try decoder.singleValueContainer().decode(String.self)
        if let date = try? Date(value, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)) { return date }
        if let date = try? Date(value, strategy: .iso8601) { return date }
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad date"))
    }
}
