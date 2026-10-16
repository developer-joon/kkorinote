import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 리포트 (S-70/71): 반려동물·기간 선택, 요약, 병원 리포트·CSV.
struct ReportsView: View {
    @Environment(AppEnvironment.self) private var env
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>
    @State private var petID: UUID?
    @State private var period: Period = .days30
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -3, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var data: ReportData?
    @State private var showingBuilder = false
    @State private var showingPaywall = false
    @State private var csvURL: URL?
    @State private var aiFeature: AIService.Feature?

    enum Period: Hashable, CaseIterable, Identifiable {
        case days7, days30, custom
        var id: Self { self }
        var title: String {
            switch self {
            case .days7: String(localized: "최근 7일")
            case .days30: String(localized: "최근 30일")
            case .custom: String(localized: "직접 선택")
            }
        }
    }

    var body: some View {
        List {
            Section {
                Picker("반려동물", selection: $petID) {
                    ForEach(pets) { Text($0.displayName).tag(Optional($0.id)) }
                }
                Picker("기간", selection: $period) {
                    ForEach(Period.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if period == .custom {
                    DatePicker("시작", selection: $customStart, in: ...customEnd, displayedComponents: .date)
                    DatePicker("끝", selection: $customEnd, in: customStart...Date(), displayedComponents: .date)
                }
            }
            if let data {
                SummarySection(data: data)
                if env.ai.isConfigured {
                    Section {
                        Button(AIService.Feature.periodSummary.title, systemImage: "sparkles") { aiFeature = .periodSummary }
                        Button(AIService.Feature.missingInfo.title, systemImage: "sparkles") { aiFeature = .missingInfo }
                    } header: {
                        Text("AI 정리 (Pro)")
                    }
                    .disabled(data.entries.isEmpty && data.doseStats.isEmpty)
                }
                Section {
                    Button("병원 리포트 만들기 (PDF)", systemImage: "doc.richtext") { showingBuilder = true }
                        .disabled(data.entries.isEmpty && data.doseStats.isEmpty)
                    if let csvURL {
                        ShareLink(item: csvURL) { Label("CSV 공유", systemImage: "tablecells") }
                    } else {
                        Button("CSV 내보내기", systemImage: "tablecells") { exportCSV(data) }
                            .disabled(data.entries.isEmpty)
                    }
                } footer: {
                    if env.entitlement != .pro {
                        Text("무료 버전은 최근 30일 기본 리포트를 만들 수 있어요. 기간·항목 선택과 CSV는 Pro 기능이에요.")
                    }
                }
                if data.entries.isEmpty && data.doseStats.isEmpty {
                    Section { Text("이 기간에는 기록이 없어요. 기간을 바꿔 보세요.").foregroundStyle(.secondary) }
                }
            }
            Section { MedicalDisclaimer() }
        }
        .navigationTitle("리포트")
        .onAppear {
            if petID == nil { petID = env.settings.selectedPetID ?? pets.first?.id }
            reload()
        }
        .onChange(of: petID) { reload() }
        .onChange(of: period) { _, new in
            if new == .custom, env.entitlement != .pro {
                period = .days30
                showingPaywall = true
            }
            reload()
        }
        .onChange(of: customStart) { reload() }
        .onChange(of: customEnd) { reload() }
        .onDisappear { if let csvURL { try? FileManager.default.removeItem(at: csvURL.deletingLastPathComponent()) } }
        .sheet(isPresented: $showingBuilder) {
            if let data { ReportBuilderView(data: data) }
        }
        .sheet(isPresented: $showingPaywall) { NavigationStack { PaywallView(reason: .report) } }
        .sheet(item: $aiFeature) { feature in
            if let data { AIFeatureView(feature: feature, pet: data.pet, interval: data.interval) }
        }
    }

    private var interval: DateInterval {
        let calendar = Calendar.current
        let endOfToday = calendar.startOfDay(for: Date()).addingTimeInterval(86_400)
        switch period {
        case .days7: return DateInterval(start: endOfToday.addingTimeInterval(-7 * 86_400), end: endOfToday)
        case .days30: return DateInterval(start: endOfToday.addingTimeInterval(-30 * 86_400), end: endOfToday)
        case .custom:
            return DateInterval(start: calendar.startOfDay(for: customStart), end: calendar.startOfDay(for: customEnd).addingTimeInterval(86_400))
        }
    }

    private func reload() {
        csvURL = nil
        guard let pet = pets.first(where: { $0.id == petID }) else {
            data = nil
            return
        }
        data = try? ReportData.load(pet: pet, interval: interval, context: env.context)
    }

    private func exportCSV(_ data: ReportData) {
        guard env.entitlement == .pro else {
            showingPaywall = true
            return
        }
        var lines = [CSV.row(["occurred_at", "pet", "kind", "summary", "note", "author", "edited"])]
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        for entry in data.entries {
            lines.append(CSV.row([
                formatter.string(from: entry.occurredAt ?? Date()), data.pet.displayName, entry.kind?.title ?? "",
                entry.decodedPayload?.summary(weightUnit: env.settings.weightUnit) ?? "", entry.note ?? "",
                entry.authorName ?? "", entry.revision > 0 ? "Y" : "",
            ]))
        }
        Analytics.track(.csvExported)
        let bom = Data([0xEF, 0xBB, 0xBF]) // 엑셀에서 한글이 깨지지 않도록 UTF-8 BOM
        csvURL = TemporaryFiles.write(bom + Data(lines.joined(separator: "\r\n").utf8), name: "\(data.pet.displayName)-records.csv")
    }
}

/// 기간 요약 (FR-RPT-02).
struct SummarySection: View {
    let data: ReportData
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Section("요약") {
            ForEach(data.countsByKind, id: \.0) { kind, count in
                LabeledContent {
                    Text(String(localized: "\(count)회"))
                } label: {
                    Label(kind.title, systemImage: kind.symbolName)
                }
            }
            if let rate = data.doseCompletionRate {
                LabeledContent("투약 완료율", value: "\(rate)%")
            }
            if let change = WeightTrend.change(data.weights) {
                let unit = env.settings.weightUnit
                let delta = WeightUnit.kg.convert(change.kilograms, to: unit)
                LabeledContent("체중 변화", value: "\(delta > 0 ? "+" : "")\(unit.format(delta))")
            }
            ForEach(data.vetCostTotals, id: \.currency) { total in
                LabeledContent("병원비") { Text(total.amount, format: .currency(code: total.currency)) }
            }
            if !data.symptoms.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("기록된 증상").font(.subheadline.weight(.semibold))
                    ForEach(data.symptoms) { entry in
                        Text("\(entry.occurredAt?.formatted(date: .abbreviated, time: .shortened) ?? "") · \(entry.decodedPayload?.summary(weightUnit: env.settings.weightUnit) ?? "")")
                            .font(.footnote)
                    }
                }
            }
        }
    }
}

/// PDF 설정 (S-72) → 미리보기 (S-73) → 공유. 공유 시트가 닫히면 임시 파일을 지운다.
struct ReportBuilderView: View {
    let data: ReportData
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var options: ReportOptions
    @State private var preview: URL?
    @State private var showingAI = false

    init(data: ReportData) {
        self.data = data
        _options = State(initialValue: ReportOptions(interval: data.interval))
    }

    var body: some View {
        NavigationStack {
            Form {
                if env.entitlement == .pro {
                    Section("포함할 항목") {
                        ForEach(ReportOptions.Section.allCases) { section in
                            Toggle(section.title, isOn: Binding(
                                get: { options.sections.contains(section) },
                                set: { if $0 { options.sections.insert(section) } else { options.sections.remove(section) } }))
                        }
                        Toggle("체중 그래프", isOn: $options.includeWeightChart)
                    }
                    if env.ai.isConfigured {
                        Section {
                            Button(options.aiQuestions == nil ? "AI로 병원 질문 목록 만들기" : "AI 질문 목록 다시 만들기", systemImage: "sparkles") {
                                showingAI = true
                            }
                            if let questions = options.aiQuestions {
                                Text(questions).font(.footnote)
                                Button("질문 목록 빼기", role: .destructive) { options.aiQuestions = nil }
                            }
                        } footer: {
                            Text("AI 생성 내용은 리포트에 따로 표시돼요.")
                        }
                    }
                }
                Section {
                    Toggle("메모 포함", isOn: $options.includeNotes)
                    Toggle("작성자 이름 포함", isOn: $options.includeAuthorNames)
                    Toggle("등록번호·마이크로칩·보험 포함", isOn: $options.includeIdentifiers)
                } header: {
                    Text("민감정보")
                } footer: {
                    Text("공유하기 전에 미리보기에서 내용을 확인해 주세요.")
                }
                Section {
                    NavigationLink("미리보기") {
                        ReportPreview(url: preview)
                            .onAppear(perform: render)
                    }
                }
            }
            .navigationTitle("병원 리포트")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .onDisappear(perform: cleanUp)
            .sheet(isPresented: $showingAI) {
                AIFeatureView(feature: .vetQuestions, pet: data.pet, interval: data.interval) { text in
                    options.aiQuestions = text
                }
            }
        }
    }

    private func render() {
        cleanUp()
        var effective = options
        if env.entitlement != .pro {
            effective = ReportOptions.freeDefault()
            effective.includeNotes = options.includeNotes
            effective.includeAuthorNames = options.includeAuthorNames
            effective.includeIdentifiers = options.includeIdentifiers
        }
        let source = env.entitlement == .pro ? data : ((try? ReportData.load(pet: data.pet, interval: effective.interval, context: env.context)) ?? data)
        let pdf = VetReportRenderer(data: source, options: effective, weightUnit: env.settings.weightUnit,
                                    generatedAt: Date(), authorName: env.settings.authorName).render()
        preview = TemporaryFiles.write(pdf, name: "\(data.pet.displayName)-report.pdf")
        Analytics.track(.reportPDFGenerated)
    }

    private func cleanUp() {
        if let preview { try? FileManager.default.removeItem(at: preview.deletingLastPathComponent()) }
        preview = nil
    }
}

struct ReportPreview: View {
    let url: URL?

    var body: some View {
        Group {
            if let url, let data = try? Data(contentsOf: url) {
                PDFKitView(data: data)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("미리보기")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let url { ShareLink(item: url) }
        }
    }
}

extension AIService.Feature: Identifiable {
    var id: String { rawValue }
}
