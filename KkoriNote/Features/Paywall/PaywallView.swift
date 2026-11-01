import KkoriDomain
import StoreKit
import SwiftUI

/// Pro 결제 화면 (S-90, FR-IAP-02). 가격·결제 주기·자동 갱신·체험 종료일·해지 방법을 구매 버튼 가까이에 표시한다.
struct PaywallView: View {
    enum Reason {
        case secondPet, sharing, attachments, report, charts, ai, widgets, settings
    }

    let reason: Reason
    /// 시트로 열 때만 "닫기"를 둔다. 더보기에서 푸시로 열면 뒤로 버튼이 있다.
    var showsClose = true
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID: String?
    @State private var purchasing = false
    @State private var message: String?
    @State private var showingManage = false
    @State private var refundTransactionID: UInt64?

    var body: some View {
        let purchases = env.purchases!
        List {
            Section {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("꼬리노트 Pro").font(.largeTitle.bold())
                    Text(headline).foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
            }
            if env.entitlement == .pro {
                activeSection(purchases)
            }
            Section {
                benefit("pawprint.fill", "반려동물 무제한")
                benefit("person.2.fill", "가족·펫시터와 함께 돌보기")
                benefit("doc.richtext.fill", "기간·항목을 고르는 병원 리포트, CSV")
                benefit("paperclip", "사진·문서 첨부 무제한")
                benefit("chart.xyaxis.line", "전체 기간 그래프와 리필 알림")
                benefit("sparkles", "AI 기록 요약과 병원 질문 정리 (월 30회)")
                benefit("rectangle.slash", "광고 없음")
            } footer: {
                Text("기존 기록 조회·내보내기와 투약 알림은 무료에서도 제한 없이 쓸 수 있어요.")
            }
            if env.entitlement != .pro {
                productSection(purchases)
            }
            Section {
                Button("구매 복원") { Task { await restore(purchases) } }
                Link("이용약관 (EULA)", destination: AppLinks.appleEULA)
                Link("개인정보처리방침", destination: AppLinks.privacyPolicy)
            }
        }
        .navigationTitle("꼬리노트 Pro")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsClose {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            }
        }
        .task {
            Analytics.track(.paywallShown)
            if purchases.products.isEmpty { await purchases.loadProducts() }
            if selectedID == nil { selectedID = PurchaseService.ProductID.yearly }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("확인") {}
        }
        .manageSubscriptionsSheet(isPresented: $showingManage)
        .refundRequestSheet(for: refundTransactionID ?? 0, isPresented: Binding(
            get: { refundTransactionID != nil }, set: { if !$0 { refundTransactionID = nil } }))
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
                    Button("다시 시도") { Task { await purchases.loadProducts() } }
                }
            case .loaded:
                ForEach(purchases.products, id: \.id) { product in
                    productRow(product, purchases: purchases)
                }
                Button {
                    Task { await buy(purchases) }
                } label: {
                    HStack {
                        Spacer()
                        if purchasing { ProgressView() } else { Text(buttonTitle(purchases)).font(.headline) }
                        Spacer()
                    }
                    .frame(minHeight: minimumTapTarget)
                }
                .buttonStyle(.borderedProminent)
                .disabled(purchasing || selectedProduct(purchases) == nil)
                .listRowBackground(Color.clear)
            }
        } footer: {
            Text(legalText(purchases))
        }
    }

    private func productRow(_ product: Product, purchases: PurchaseService) -> some View {
        let selected = selectedID == product.id
        return Button { selectedID = product.id } label: {
            HStack {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(product.displayName).font(.headline)
                    Text("\(product.displayPrice) / \(product.periodDescription)").font(.subheadline)
                    if product.id == PurchaseService.ProductID.yearly, purchases.eligibleForTrial, let trial = product.trialDescription {
                        Text(trial).font(.caption.weight(.semibold)).foregroundStyle(.tint)
                    }
                }
                Spacer()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func activeSection(_ purchases: PurchaseService) -> some View {
        Section("구독 중") {
            if let id = purchases.activeProductID, let product = purchases.products.first(where: { $0.id == id }) {
                LabeledContent("상품", value: product.displayName)
            }
            if let expiration = purchases.expirationDate {
                LabeledContent(purchases.willAutoRenew ? "다음 결제일" : "이용 종료일", value: expiration.formatted(date: .long, time: .omitted))
            }
            if purchases.hasBillingIssue {
                Label("결제에 문제가 있어요. 결제 수단을 확인해 주세요. 확인하는 동안 Pro 기능은 계속 쓸 수 있어요.", systemImage: "creditcard.trianglebadge.exclamationmark")
                    .foregroundStyle(.orange)
            }
            Button("구독 관리·해지") { showingManage = true }
            Button("환불 요청") {
                Task {
                    for await result in Transaction.currentEntitlements {
                        if case .verified(let transaction) = result, PurchaseService.ProductID.all.contains(transaction.productID) {
                            refundTransactionID = transaction.id
                            break
                        }
                    }
                }
            }
        }
    }

    private func selectedProduct(_ purchases: PurchaseService) -> Product? {
        purchases.products.first { $0.id == selectedID }
    }

    private func buttonTitle(_ purchases: PurchaseService) -> String {
        guard let product = selectedProduct(purchases) else { return String(localized: "구독하기") }
        if product.id == PurchaseService.ProductID.yearly, purchases.eligibleForTrial, product.trialDescription != nil {
            return String(localized: "무료 체험 시작")
        }
        return String(localized: "\(product.displayPrice) 구독하기")
    }

    /// 자동 갱신 고지 (FR-IAP-02, 지침 3.1.2).
    private func legalText(_ purchases: PurchaseService) -> String {
        var text = String(localized: "구독은 현재 기간이 끝나기 24시간 전까지 해지하지 않으면 같은 가격으로 자동 갱신돼요. 결제는 Apple 계정으로 청구되며, 설정 > Apple 계정 > 구독에서 언제든 해지할 수 있어요.")
        if let product = selectedProduct(purchases), product.id == PurchaseService.ProductID.yearly,
           purchases.eligibleForTrial, let trial = product.trialDescription,
           let offer = product.subscription?.introductoryOffer {
            let days = offer.period.unit == .week ? offer.period.value * 7 : offer.period.value
            let firstCharge = Calendar.current.date(byAdding: .day, value: days * offer.periodCount, to: Date()) ?? Date()
            text = String(localized: "\(trial) 후 \(firstCharge.formatted(date: .long, time: .omitted))부터 \(product.displayPrice)가 매년 결제돼요. 체험 기간 중 해지하면 요금이 청구되지 않아요. ") + text
        }
        return text
    }

    private func buy(_ purchases: PurchaseService) async {
        guard let product = selectedProduct(purchases) else { return }
        purchasing = true
        defer { purchasing = false }
        switch await purchases.purchase(product) {
        case .purchased:
            Analytics.track(.purchaseCompleted)
            dismiss()
        case .pending:
            Analytics.track(.purchasePending)
            message = String(localized: "승인을 기다리고 있어요. 승인되면 자동으로 Pro가 적용돼요.")
        case .cancelled:
            break
        case .failed:
            message = String(localized: "구매를 완료하지 못했어요. 잠시 후 다시 시도해 주세요.")
        }
    }

    private func restore(_ purchases: PurchaseService) async {
        let restored = await purchases.restore()
        if restored { Analytics.track(.purchaseRestored) }
        message = restored ? String(localized: "Pro를 복원했어요.") : String(localized: "복원할 구매 내역이 없어요.")
    }

    private var headline: LocalizedStringKey {
        switch reason {
        case .secondPet: "무료 버전은 반려동물 1마리까지 등록할 수 있어요."
        case .sharing: "가족과 함께 돌보려면 Pro가 필요해요."
        case .attachments: "무료 버전은 첨부 30개까지 저장할 수 있어요."
        case .report: "기간과 항목을 고르는 리포트는 Pro 기능이에요."
        case .charts: "무료 버전은 최근 90일 그래프를 볼 수 있어요."
        case .ai: "AI 기능은 Pro에서 쓸 수 있어요."
        case .widgets: "추가 위젯은 Pro 기능이에요."
        case .settings: "더 많은 반려동물과 가족을 위한 기능을 열어 보세요."
        }
    }

    private func benefit(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label { Text(text) } icon: { Image(systemName: symbol).foregroundStyle(.tint) }
    }
}
