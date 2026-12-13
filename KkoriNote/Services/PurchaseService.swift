import Foundation
import Observation
import StoreKit

/// StoreKit 2 광고 제거 1회 구매 (ADR-0007).
/// 권한의 1차 원천은 Transaction.currentEntitlements이며, 앱 실행·복귀·거래 갱신 시 다시 계산한다.
@Observable
final class PurchaseService {
    static let removeAdsProductID = "ai.breadlab.kkorinote.removeads"
    /// 1.0은 판매하지 않아 진입점(더보기 메뉴, 리포트 뒤 안내)을 숨긴다 (ADR-0008). 구매 확인 코드는 그대로 둔다.
    static let isOffered = false

    enum LoadState: Equatable { case idle, loading, loaded, failed }

    enum PurchaseOutcome: Equatable {
        case purchased, pending, cancelled, failed
    }

    private(set) var product: Product?
    private(set) var loadState: LoadState = .idle
    private(set) var adsRemoved = false
    /// 환불 요청 시트에 넘길 거래 ID.
    private(set) var transactionID: UInt64?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private let onChange: (Bool) -> Void

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refresh()
            }
        }
    }

    deinit { updatesTask?.cancel() }

    func loadProduct() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            product = try await Product.products(for: [Self.removeAdsProductID]).first
            loadState = product == nil ? .failed : .loaded
        } catch {
            loadState = .failed
        }
    }

    func refresh() async {
        var active: Transaction?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.productID == Self.removeAdsProductID,
                  transaction.revocationDate == nil else { continue }
            active = transaction
        }
        transactionID = active?.id
        adsRemoved = active != nil
        onChange(adsRemoved)
    }

    func purchase(_ product: Product) async -> PurchaseOutcome {
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { return .failed }
                await transaction.finish()
                await refresh()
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
        await refresh()
        return adsRemoved
    }
}
