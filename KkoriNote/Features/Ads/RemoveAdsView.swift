import StoreKit
import SwiftUI

/// 광고 제거 1회 구매 (S-90, ADR-0007). 광고 외의 기능은 구매와 무관하게 모두 쓸 수 있다.
struct RemoveAdsView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var purchasing = false
    @State private var message: String?
    @State private var showingRefund = false

    var body: some View {
        let purchases = env.purchases!
        List {
            Section {
                Text("한 번만 결제하면 광고가 사라져요.")
            } footer: {
                Text("다른 기능은 구매와 상관없이 모두 쓸 수 있어요.")
            }
            if env.adsRemoved {
                Section {
                    Label("광고가 제거되었어요.", systemImage: "checkmark.circle.fill")
                    if purchases.transactionID != nil {
                        Button("환불 요청") { showingRefund = true }
                    }
                }
            } else {
                productSection(purchases)
            }
            Section {
                Button("구매 복원") { Task { await restore(purchases) } }
                Link("이용약관 (EULA)", destination: AppLinks.appleEULA)
                Link("개인정보처리방침", destination: AppLinks.privacyPolicy)
            }
        }
        .navigationTitle("광고 제거")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            Analytics.track(.paywallShown)
            if purchases.product == nil { await purchases.loadProduct() }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("확인") {}
        }
        .refundRequestSheet(for: purchases.transactionID ?? 0, isPresented: $showingRefund)
    }

    @ViewBuilder
    private func productSection(_ purchases: PurchaseService) -> some View {
        Section {
            switch purchases.loadState {
            case .idle, .loading:
                HStack { Spacer(); ProgressView(); Spacer() }
            case .failed:
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text(env.network.isOnline ? "상품 정보를 불러오지 못했어요." : "인터넷에 연결하면 구매할 수 있어요.")
                    Button("다시 시도") { Task { await purchases.loadProduct() } }
                }
            case .loaded:
                if let product = purchases.product {
                    Button {
                        Task { await buy(product, purchases) }
                    } label: {
                        HStack {
                            Spacer()
                            if purchasing { ProgressView() } else { Text("\(product.displayPrice) 구매하기").font(.headline) }
                            Spacer()
                        }
                        .frame(minHeight: minimumTapTarget)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(purchasing)
                    .listRowBackground(Color.clear)
                }
            }
        } footer: {
            Text("결제는 Apple 계정으로 청구돼요. 같은 Apple 계정을 쓰는 다른 기기에서는 구매 복원으로 적용할 수 있어요.")
        }
    }

    private func buy(_ product: Product, _ purchases: PurchaseService) async {
        purchasing = true
        defer { purchasing = false }
        switch await purchases.purchase(product) {
        case .purchased:
            Analytics.track(.purchaseCompleted)
        case .pending:
            Analytics.track(.purchasePending)
            message = String(localized: "승인을 기다리고 있어요. 승인되면 자동으로 광고가 사라져요.")
        case .cancelled:
            break
        case .failed:
            message = String(localized: "구매를 완료하지 못했어요. 잠시 후 다시 시도해 주세요.")
        }
    }

    private func restore(_ purchases: PurchaseService) async {
        let restored = await purchases.restore()
        if restored { Analytics.track(.purchaseRestored) }
        message = restored ? String(localized: "구매를 복원했어요.") : String(localized: "복원할 구매 내역이 없어요.")
    }
}
