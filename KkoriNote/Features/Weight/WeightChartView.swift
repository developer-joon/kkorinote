import Charts
import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 체중 그래프 (S-48, FR-WGT-03~06). 무료는 최근 90일 그래프, 목록은 전체 조회 가능.
struct WeightChartView: View {
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env
    @FetchRequest private var entries: FetchedResults<CDEntry>
    @State private var range: Range = .threeMonths
    @State private var adding = false
    @State private var showingPaywall = false

    enum Range: CaseIterable, Identifiable {
        case month, threeMonths, year, all
        var id: Self { self }
        var title: String {
            switch self {
            case .month: String(localized: "1개월")
            case .threeMonths: String(localized: "3개월")
            case .year: String(localized: "1년")
            case .all: String(localized: "전체")
            }
        }
        var days: Int? {
            switch self {
            case .month: 30
            case .threeMonths: 90
            case .year: 365
            case .all: nil
            }
        }
    }

    init(petID: UUID?) {
        self.petID = petID
        _entries = FetchRequest(fetchRequest: EntryRepository.timelineRequest(petIDs: petID.map { [$0] }, kinds: [.weight]))
    }

    var body: some View {
        List {
            if petID == nil {
                Text("그래프는 반려동물을 한 마리 선택하면 보여요.").foregroundStyle(.secondary)
            } else {
                Section {
                    Picker("기간", selection: $range) {
                        ForEach(Range.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: range) { _, new in
                        if !isAllowed(new) {
                            range = .threeMonths
                            showingPaywall = true
                        }
                    }
                    chart
                    if let change = WeightTrend.change(chartPoints) {
                        LabeledContent("변화") {
                            Text(changeText(change))
                        }
                    }
                    if WeightTrend.hasNotableChange(allPoints, now: Date()) {
                        Label("최근 체중 변화가 있어요. 궁금하면 수의사와 상담해 보세요.", systemImage: "info.circle")
                            .font(.footnote)
                    }
                }
            }
            Section("기록") {
                ForEach(entries) { entry in
                    NavigationLink(value: entry) {
                        HStack {
                            Text(entry.occurredAt ?? Date(), format: .dateTime.year().month().day())
                            Spacer()
                            if case .weight(let w) = entry.decodedPayload {
                                if w.excludedFromChart {
                                    StatusLabel(text: "그래프 제외", systemImage: "eye.slash", tone: .neutral)
                                }
                                Text(env.settings.weightUnit.format(w.unit.convert(w.value, to: env.settings.weightUnit)))
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            Section { MedicalDisclaimer() }
        }
        .navigationTitle("체중")
        .toolbar { Button("체중 기록", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { EntryEditorView(mode: .create(petID: petID, kind: .weight)) }
        .sheet(isPresented: $showingPaywall) { NavigationStack { PaywallView(reason: .charts) } }
    }

    private func isAllowed(_ range: Range) -> Bool {
        env.entitlement == .pro || (range.days ?? .max) <= FreeTierPolicy.chartWindowDays
    }

    private var allPoints: [WeightTrend.Point] {
        entries.compactMap { entry in
            guard case .weight(let w) = entry.decodedPayload, let date = entry.occurredAt else { return nil }
            return WeightTrend.Point(date: date, kilograms: w.kilograms(), excluded: w.excludedFromChart)
        }
    }

    private var chartPoints: [WeightTrend.Point] {
        guard let days = range.days else { return allPoints }
        let start = Date().addingTimeInterval(-Double(days) * 86_400)
        return allPoints.filter { $0.date >= start }
    }

    private var chart: some View {
        let unit = env.settings.weightUnit
        let points = chartPoints.filter { !$0.excluded }.sorted { $0.date < $1.date }
        return Chart(points, id: \.date) { point in
            LineMark(x: .value("날짜", point.date), y: .value("체중", WeightUnit.kg.convert(point.kilograms, to: unit)))
                .interpolationMethod(.monotone)
            PointMark(x: .value("날짜", point.date), y: .value("체중", WeightUnit.kg.convert(point.kilograms, to: unit)))
                .symbolSize(30)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(unit.symbol)
        .frame(height: 220)
        .overlay {
            if points.count < 2 {
                Text("체중을 두 번 이상 기록하면 그래프가 보여요.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("체중 그래프")
        .accessibilityValue(points.last.map { "최근 \(unit.format(WeightUnit.kg.convert($0.kilograms, to: unit)))" } ?? "")
    }

    private func changeText(_ change: WeightTrend.Change) -> String {
        let unit = env.settings.weightUnit
        let delta = WeightUnit.kg.convert(change.kilograms, to: unit)
        let sign = delta > 0 ? "+" : ""
        return "\(sign)\(unit.format(delta)) (\(sign)\(change.percent.formatted(.number.precision(.fractionLength(1))))%)"
    }
}
