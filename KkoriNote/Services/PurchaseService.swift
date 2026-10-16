import Foundation
import KkoriDomain
import Observation
import StoreKit

/// StoreKit 2 구독 (FR-IAP-01~05, MONETIZATION §3).
/// 권한의 1차 원천은 Transaction.currentEntitlements이며, 앱 실행·복귀·거래 갱신 시 다시 계산한다.
@Observable
final class PurchaseService {
    enum ProductID {
        static let monthly = "ai.breadlab.kkorinote.pro.monthly"
        static let yearly = "ai.breadlab.kkorinote.pro.yearly"
        static let all = [yearly, monthly]
    }

    enum LoadState: Equatable { case idle, loading, loaded, failed }

    enum PurchaseOutcome: Equatable {
        case purchased, pending, cancelled, failed
    }

    private(set) var products: [Product] = []
    private(set) var loadState: LoadState = .idle
    private(set) var entitlement: Entitlement = .free
    /// 청구 문제(유예 기간)로 결제 수단 확인이 필요한 상태.
    private(set) var hasBillingIssue = false
    private(set) var activeProductID: String?
    private(set) var expirationDate: Date?
    private(set) var willAutoRenew = true
    /// AI 게이트웨이가 서버에서 검증할 최신 거래 (ADR-0005).
    private(set) var latestTransactionJWS: String?
    /// AI 게이트웨이가 App Store Server API로 조회할 거래 ID.
    private(set) var latestTransactionID: UInt64?
    private(set) var eligibleForTrial = false

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private let onEntitlementChange: (Entitlement) -> Void
    @ObservationIgnored private let appAccountToken: () -> UUID?

    init(appAccountToken: @escaping () -> UUID?, onEntitlementChange: @escaping (Entitlement) -> Void) {
        self.appAccountToken = appAccountToken
        self.onEntitlementChange = onEntitlementChange
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlement()
            }
        }
    }

    deinit { updatesTask?.cancel() }

    func loadProducts() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            let loaded = try await Product.products(for: ProductID.all)
            products = loaded.sorted { lhs, _ in lhs.id == ProductID.yearly }
            if let yearly = products.first(where: { $0.id == ProductID.yearly }), let subscription = yearly.subscription {
                eligibleForTrial = await subscription.isEligibleForIntroOffer
            }
            loadState = products.isEmpty ? .failed : .loaded
        } catch {
            loadState = .failed
        }
    }

    func refreshEntitlement() async {
        var active: Transaction?
        var jws: String?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, ProductID.all.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if active == nil || (transaction.expirationDate ?? .distantFuture) > (active?.expirationDate ?? .distantPast) {
                active = transaction
                jws = result.jwsRepresentation
            }
        }
        activeProductID = active?.productID
        expirationDate = active?.expirationDate
        latestTransactionJWS = jws
        latestTransactionID = active?.id
        hasBillingIssue = false
        willAutoRenew = true

        if let product = products.first(where: { $0.id == ProductID.yearly }) ?? products.first,
           let statuses = try? await product.subscription?.status {
            for status in statuses {
                guard case .verified(let renewal) = status.renewalInfo else { continue }
                if status.state == .inGracePeriod || status.state == .inBillingRetryPeriod { hasBillingIssue = true }
                if case .verified(let transaction) = status.transaction, transaction.productID == activeProductID {
                    willAutoRenew = renewal.willAutoRenew
                }
            }
        }
        let newValue: Entitlement = active == nil ? .free : .pro
        if newValue != entitlement {
            entitlement = newValue
        }
        onEntitlementChange(newValue)
    }

    func purchase(_ product: Product) async -> PurchaseOutcome {
        var options: Set<Product.PurchaseOption> = []
        if let token = appAccountToken() { options.insert(.appAccountToken(token)) }
        do {
            switch try await product.purchase(options: options) {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { return .failed }
                await transaction.finish()
                await refreshEntitlement()
                return .purchased
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// 구매 복원 (지침 3.1.1). App Store와 동기화한 뒤 권한을 다시 계산한다.
    func restore() async -> Bool {
        try? await AppStore.sync()
        await refreshEntitlement()
        return entitlement == .pro
    }
}

extension Product {
    var periodDescription: String {
        guard let period = subscription?.subscriptionPeriod else { return "" }
        switch period.unit {
        case .month where period.value == 1: return String(localized: "매월")
        case .year where period.value == 1: return String(localized: "매년")
        case .week: return String(localized: "\(period.value)주마다")
        case .day: return String(localized: "\(period.value)일마다")
        case .month: return String(localized: "\(period.value)개월마다")
        case .year: return String(localized: "\(period.value)년마다")
        @unknown default: return ""
        }
    }

    var trialDescription: String? {
        guard let offer = subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        let period = offer.period
        switch period.unit {
        case .day: return String(localized: "\(period.value * offer.periodCount)일 무료 체험")
        case .week: return String(localized: "\(period.value * 7 * offer.periodCount)일 무료 체험")
        case .month: return String(localized: "\(period.value * offer.periodCount)개월 무료 체험")
        case .year: return String(localized: "\(period.value * offer.periodCount)년 무료 체험")
        @unknown default: return nil
        }
    }
}
