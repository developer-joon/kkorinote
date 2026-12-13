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
    @State private var reportGenerated = false
    @State private var showingRemoveAds = false
    @State private var csvURL: URL?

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
                Section {
                    Button("병원 리포트 만들기 (PDF)", systemImage: "doc.richtext") { showingBuilder = true }
                        .disabled(data.entries.isEmpty && data.doseStats.isEmpty)
                    if let csvURL {
                        ShareLink(item: csvURL) { Label("CSV 공유", systemImage: "tablecells") }
                    } else {
                        Button("CSV 내보내기", systemImage: "tablecells") { exportCSV(data) }
                            .disabled(data.entries.isEmpty)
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
        .onChange(of: period) { reload() }
        .onChange(of: customStart) { reload() }
        .onChange(of: customEnd) { reload() }
        .onDisappear { if let csvURL { try? FileManager.default.removeItem(at: csvURL.deletingLastPathComponent()) } }
        .sheet(isPresented: $showingBuilder, onDismiss: offerRemoveAds) {
            if let data { ReportBuilderView(data: data) { reportGenerated = true } }
        }
        .sheet(isPresented: $showingRemoveAds) {
            NavigationStack {
                RemoveAdsView()
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { showingRemoveAds = false } } }
            }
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

    /// 리포트를 만든 뒤 광고 제거를 안내한다 (ADR-0007). 추모 중인 반려동물의 리포트에서는 하지 않는다.
    private func offerRemoveAds() {
        defer { reportGenerated = false }
        guard PurchaseService.isOffered, reportGenerated, data?.pet.status == .active, env.adsAllowed, env.adConsent.canRequestAds, AdBanner.unitID(for: .settings) != nil,
              RemoveAdsPrompt.shouldShow(lastShownAt: env.settings.removeAdsPromptedAt, now: Date()) else { return }
        env.settings.removeAdsPromptedAt = Date()
        env.toasts.show(Toast(message: String(localized: "광고 없이 쓰고 싶으신가요?"), actions: [
            Toast.Action(title: String(localized: "광고 제거")) { showingRemoveAds = true },
        ]), duration: .seconds(6))
    }

    private func exportCSV(_ data: ReportData) {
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
    let onGenerated: () -> Void
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var options: ReportOptions
    @State private var preview: URL?

    init(data: ReportData, onGenerated: @escaping () -> Void) {
        self.data = data
        self.onGenerated = onGenerated
        _options = State(initialValue: ReportOptions(interval: data.interval))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("포함할 항목") {
                    ForEach(ReportOptions.Section.allCases) { section in
                        Toggle(section.title, isOn: Binding(
                            get: { options.sections.contains(section) },
                            set: { if $0 { options.sections.insert(section) } else { options.sections.remove(section) } }))
                    }
                    Toggle("체중 그래프", isOn: $options.includeWeightChart)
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
        }
        // Form에 두면 미리보기로 넘어갈 때도 불려 방금 만든 PDF를 지운다. 시트가 닫힐 때만 정리한다.
        .onDisappear(perform: cleanUp)
    }

    private func render() {
        cleanUp()
        let pdf = VetReportRenderer(data: data, options: options, weightUnit: env.settings.weightUnit,
                                    generatedAt: Date(), authorName: env.settings.authorName).render()
        preview = TemporaryFiles.write(pdf, name: "\(data.pet.displayName)-report.pdf")
        Analytics.track(.reportPDFGenerated)
        onGenerated()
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
