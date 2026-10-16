import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

extension AIService.Feature {
    var title: String {
        switch self {
        case .periodSummary: String(localized: "AI 기간 요약")
        case .vetQuestions: String(localized: "AI 병원 질문 목록")
        case .missingInfo: String(localized: "AI 빠진 정보 정리")
        case .structureNote: String(localized: "메모로 한 번에 기록")
        }
    }
}

/// AI 기능 공통 화면 (UF-09): Pro·동의 확인 → 보낼 내용 미리보기 → 실행 → 결과(AI 생성 표기, 위험 안내) / 실패 시 기본 요약.
struct AIFeatureView: View {
    let feature: AIService.Feature
    let pet: CDPet
    let interval: DateInterval
    var onUse: ((String) -> Void)?

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var data: ReportData?
    @State private var includeNotes = false
    @State private var tier: AIService.Tier = .standard
    @State private var requestID = UUID()
    @State private var running = false
    @State private var result: AIService.Response?
    @State private var failure: AIService.AIError?
    @State private var showingConsent = false
    @State private var showingPaywall = false

    var body: some View {
        NavigationStack {
            List {
                if env.entitlement != .pro {
                    Section {
                        Text("AI 기능은 꼬리노트 Pro에서 쓸 수 있어요.")
                        Button("Pro 알아보기") { showingPaywall = true }
                    }
                } else if let result {
                    resultSection(result)
                } else {
                    requestSections
                }
                if failure != nil, let data {
                    Section { Text(failure?.message ?? "").foregroundStyle(.secondary) }
                    SummarySection(data: data)
                }
                Section { MedicalDisclaimer() }
            }
            .navigationTitle(feature.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .task {
                data = try? ReportData.load(pet: pet, interval: interval, context: env.context)
                await env.ai.refreshCredits()
            }
            .sheet(isPresented: $showingConsent) { AIConsentView() }
            .sheet(isPresented: $showingPaywall) { NavigationStack { PaywallView(reason: .ai) } }
        }
    }

    @ViewBuilder
    private var requestSections: some View {
        Section {
            if let data {
                LabeledContent("보낼 기록", value: String(localized: "\(data.entries.count + data.doseStats.count)개"))
                LabeledContent("기간", value: "\(interval.start.formatted(date: .abbreviated, time: .omitted)) ~ \(interval.end.addingTimeInterval(-1).formatted(date: .abbreviated, time: .omitted))")
            }
            Toggle("메모 내용도 보내기", isOn: $includeNotes)
        } header: {
            Text("보낼 내용")
        } footer: {
            Text("반려동물·사람 이름, 연락처, 등록번호, 사진은 보내지 않아요. 메모는 켠 경우에만 이름을 가린 뒤 보내요.")
        }
        if feature == .missingInfo, let data {
            Section("앱이 찾은 빈 항목") {
                let gaps = MissingInfo.gaps(for: pet, data: data)
                if gaps.isEmpty { Text("눈에 띄는 빈 항목이 없어요.") }
                ForEach(gaps, id: \.self) { Label($0, systemImage: "circle.dashed") }
            }
        }
        Section {
            Picker("모델", selection: $tier) {
                Text("기본 (1회)").tag(AIService.Tier.standard)
                Text("자세히 (3회)").tag(AIService.Tier.advanced)
            }
            .pickerStyle(.segmented)
            if let credits = env.ai.credits {
                LabeledContent("이번 달 남은 횟수", value: "\(credits.remaining)/\(credits.monthly)")
            }
            Button {
                Task { await run() }
            } label: {
                HStack {
                    Spacer()
                    if running { ProgressView() } else { Label("만들기", systemImage: "sparkles") }
                    Spacer()
                }
                .frame(minHeight: minimumTapTarget)
            }
            .buttonStyle(.borderedProminent)
            .disabled(running || data == nil || (data?.entries.isEmpty == true && data?.doseStats.isEmpty == true))
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private func resultSection(_ result: AIService.Response) -> some View {
        if result.safetyNotice {
            Section {
                Label("기록에 응급일 수 있는 내용이 있어요. 지금 상태가 걱정되면 바로 동물병원에 문의하세요.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.headline)
            }
        }
        Section {
            Text(result.text).textSelection(.enabled)
        } header: {
            Label("AI 생성 · 수의사 의견이 아닙니다", systemImage: "sparkles")
        } footer: {
            Text("\(result.model) · \(Date().formatted(date: .abbreviated, time: .shortened))\(result.cached ? " · " + String(localized: "저장된 결과") : "")")
        }
        Section {
            if let onUse {
                Button("리포트에 넣기", systemImage: "doc.badge.plus") {
                    onUse(result.text)
                    dismiss()
                }
            }
            Button("복사", systemImage: "doc.on.doc") { UIPasteboard.general.string = result.text }
            Button("다시 만들기", systemImage: "arrow.clockwise") {
                requestID = UUID()
                self.result = nil
            }
        }
    }

    private func run() async {
        guard env.ai.hasConsent else {
            showingConsent = true
            return
        }
        guard let data else { return }
        running = true
        failure = nil
        defer { running = false }
        let builder = AIContextBuilder(pet: pet, interval: interval, data: data, weightUnit: env.settings.weightUnit,
                                       includeNotes: includeNotes, caregiverNames: caregiverNames(data))
        do {
            result = try await env.ai.run(feature: feature, tier: tier, context: builder.context(includeGaps: feature == .missingInfo),
                                          locale: Locale.current.language.languageCode?.identifier ?? "ko",
                                          transactionID: env.purchases.latestTransactionID, requestID: requestID)
        } catch {
            failure = error
        }
    }

    private func caregiverNames(_ data: ReportData) -> [String] {
        Array(Set(data.entries.compactMap(\.authorName) + [env.settings.authorName].compactMap { $0 }))
    }
}

/// AI 데이터 전송 동의 (S-75, FR-AI-05, 지침 5.1.2(i)). 동의 전에는 아무것도 보내지 않는다.
struct AIConsentView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("AI 기능을 쓰면 선택한 기간의 기록 내용이 꼬리노트 AI 서버를 거쳐 Anthropic(Claude)으로 전송돼요.")
                }
                Section("보내는 것") {
                    Label("선택한 기간의 기록 내용 (식사, 산책, 투약, 증상 등)", systemImage: "arrow.up.doc")
                    Label("반려동물 종류, 나이, 최근 체중", systemImage: "pawprint")
                    Label("메모 내용 (켠 경우에만, 이름은 가림)", systemImage: "note.text")
                }
                Section("보내지 않는 것") {
                    Label("반려동물·가족 이름, 연락처", systemImage: "person.crop.circle.badge.xmark")
                    Label("동물등록번호, 마이크로칩, 보험 정보", systemImage: "number")
                    Label("사진과 첨부 문서", systemImage: "photo")
                }
                Section("보관과 사용") {
                    Text("AI 서버는 기록 원문을 저장하지 않고, 같은 요청을 다시 보낼 때를 위해 결과만 24시간 보관해요. 사용 횟수와 비용 기록은 이름 없이 남아요.")
                    Text("보낸 내용은 AI 모델 학습에 쓰이지 않아요.")
                    Text("AI 결과는 수의사의 진단이나 처방이 아니에요.")
                }
                Section {
                    Button("동의하고 계속") {
                        env.ai.giveConsent()
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("동의하지 않음", role: .cancel) { dismiss() }
                } footer: {
                    Text("설정 > 개인정보에서 언제든 동의를 철회할 수 있어요.")
                }
            }
            .navigationTitle("AI 데이터 전송 동의")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
