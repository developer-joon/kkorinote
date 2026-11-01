import Charts
import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 기타 측정값 그래프 (FR-WGT-07). 체온·혈당 등 측정 기록을 이름별 그래프로 본다. 무료는 최근 90일 그래프, 목록은 전체.
struct MeasurementChartView: View {
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env
    @FetchRequest private var entries: FetchedResults<CDEntry>
    @State private var selectedID: String?
    @State private var adding = false

    init(petID: UUID?) {
        self.petID = petID
        _entries = FetchRequest(fetchRequest: EntryRepository.timelineRequest(petIDs: petID.map { [$0] }, kinds: [.measurement]))
    }

    var body: some View {
        let series = allSeries
        let current = series.first { $0.id == selectedID } ?? series.first
        List {
            if petID == nil {
                Text("그래프는 반려동물을 한 마리 선택하면 보여요.").foregroundStyle(.secondary)
            } else if let current {
                Section {
                    if series.count > 1 {
                        Picker("측정 항목", selection: Binding(get: { current.id }, set: { selectedID = $0 })) {
                            ForEach(series) { Text(Self.displayName($0.name)).tag($0.id) }
                        }
                    }
                    chart(current)
                } footer: {
                    if env.entitlement != .pro {
                        Text("무료 버전은 최근 90일 그래프를 볼 수 있어요. 기록은 아래 목록에서 모두 볼 수 있어요.")
                    }
                }
                Section("기록") {
                    ForEach(current.points.reversed()) { point in
                        LabeledContent {
                            Text("\(point.value.formatted()) \(current.unit)").monospacedDigit()
                        } label: {
                            Text(point.date, format: .dateTime.year().month().day().hour().minute())
                        }
                    }
                }
            }
            Section { MedicalDisclaimer() }
        }
        .overlay {
            if petID != nil && series.isEmpty {
                EmptyStateView(title: "측정 기록이 없어요", message: "체온이나 검사 수치를 기록하면 항목별 그래프로 볼 수 있어요.",
                               actionTitle: "측정 기록") { adding = true }
            }
        }
        .navigationTitle("기타 측정")
        .toolbar { Button("측정 기록", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { EntryEditorView(mode: .create(petID: petID, kind: .measurement)) }
    }

    private var allSeries: [MeasurementSeries.Series] {
        MeasurementSeries.group(entries.compactMap { entry in
            guard case .measurement(let m) = entry.decodedPayload, let id = entry.id, let date = entry.occurredAt else { return nil }
            return MeasurementSeries.Sample(id: id, date: date, measurement: m)
        })
    }

    private func chart(_ series: MeasurementSeries.Series) -> some View {
        let start = FreeTierPolicy.chartWindowStart(now: Date(), entitlement: env.entitlement)
        let points = start.map { start in series.points.filter { $0.date >= start } } ?? series.points
        return Chart(points) { point in
            LineMark(x: .value("날짜", point.date), y: .value(Self.displayName(series.name), point.value))
                .interpolationMethod(.monotone)
            PointMark(x: .value("날짜", point.date), y: .value(Self.displayName(series.name), point.value))
                .symbolSize(30)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(series.unit)
        .frame(height: 220)
        .overlay {
            if points.count < 2 {
                if series.points.count >= 2 {
                    Text("최근 90일 안의 기록이 두 개보다 적어요. 전체 기간 그래프는 Pro 기능이에요.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("두 번 이상 기록하면 그래프가 보여요.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityLabel("\(Self.displayName(series.name)) 그래프")
        .accessibilityValue(points.last.map { Text("최근 \($0.value.formatted()) \(series.unit)") } ?? Text(""))
    }

    /// 체온은 저장 이름이 고정 키라서 화면에서는 "체온"으로 보여준다 (EntryPresentation과 같은 규칙).
    static func displayName(_ name: String) -> String {
        name == EntryPayload.Measurement.temperatureName ? String(localized: "체온") : name
    }
}
