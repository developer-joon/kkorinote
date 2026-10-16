import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 약 목록 (S-40): 복용 중 / 종료됨.
struct MedicationListView: View {
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env
    @FetchRequest private var medications: FetchedResults<CDMedication>
    @State private var adding = false

    init(petID: UUID?) {
        self.petID = petID
        _medications = FetchRequest(fetchRequest: MedicationRepository.medicationsRequest(petIDs: petID.map { [$0] }))
    }

    var body: some View {
        let active = medications.filter { !$0.isEnded() }
        let ended = medications.filter { $0.isEnded() }
        List {
            if !active.isEmpty {
                Section("복용 중") { ForEach(active) { row($0) } }
            }
            if !ended.isEmpty {
                Section("종료됨") { ForEach(ended) { row($0) } }
            }
            Section { MedicalDisclaimer() }
        }
        .overlay {
            if medications.isEmpty {
                EmptyStateView(title: "등록된 약이 없어요", message: "약이나 영양제를 추가하면 시간에 맞춰 알려드려요.", actionTitle: "약 추가") { adding = true }
            }
        }
        .navigationTitle("약·영양제")
        .toolbar { Button("약 추가", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { MedicationEditorView(medication: nil, initialPetID: petID) }
        .navigationDestination(for: CDMedication.self) { MedicationDetailView(medication: $0) }
    }

    private func row(_ medication: CDMedication) -> some View {
        NavigationLink(value: medication) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    Text(medication.name ?? "").font(.headline)
                    if petID == nil { Text(medication.pet?.displayName ?? "").font(.caption).foregroundStyle(.secondary) }
                }
                Text("\(medication.doseDescription) · \(medication.currentSchedule()?.decodedRule?.summary ?? "")")
                    .font(.subheadline).foregroundStyle(.secondary)
                if medication.pet?.status == .memorial {
                    Text("추모 모드 · 알림 멈춤").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// 약 상세 (S-41): 오늘 투약, 재고, 최근 30일 이력과 완료율 (FR-MED-12).
struct MedicationDetailView: View {
    @ObservedObject var medication: CDMedication
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                LabeledContent("반려동물", value: medication.pet?.displayName ?? "")
                LabeledContent("1회 용량", value: medication.doseDescription)
                LabeledContent("방법", value: medication.route.title)
                LabeledContent("일정", value: medication.currentSchedule()?.decodedRule?.summary ?? "")
                if let start = medication.startDate.flatMap(LocalDate.init(isoString:)) {
                    LabeledContent("기간") {
                        let end = medication.endDate.flatMap(LocalDate.init(isoString:))
                        Text("\(start.startOfDay(in: .current).formatted(date: .abbreviated, time: .omitted)) ~ \(end?.startOfDay(in: .current).formatted(date: .abbreviated, time: .omitted) ?? "")")
                    }
                }
                if let note = medication.note { Text(note).foregroundStyle(.secondary) }
            }
            if medication.tracksStock {
                Section("재고") {
                    LabeledContent("남은 수량", value: "\(medication.stockQuantity.formatted()) \(medication.doseUnit ?? "")")
                    if let rule = medication.currentSchedule()?.decodedRule,
                       let days = DosePlanner.remainingDays(stock: medication.stockQuantity, doseAmount: medication.doseAmount,
                                                             dosesPerDay: DosePlanner.averageDosesPerDay(rule)) {
                        LabeledContent("남은 기간", value: String(localized: "약 \(days)일"))
                    }
                }
            }
            DoseAgendaReader(petIDs: medication.pet?.id.map { [$0] }, interval: DoseAgenda.today()) { entries in
                let mine = entries.filter { $0.medication == medication }
                if !mine.isEmpty {
                    Section("오늘") {
                        ForEach(mine) { DoseRow(entry: $0, showsPet: false) }
                    }
                }
            }
            if medication.currentSchedule()?.decodedRule == .asNeeded, env.canWrite(medication) {
                Section {
                    Button("지금 투약 기록", systemImage: "checkmark.circle") {
                        _ = try? env.doses.complete(medication: medication, scheduleID: nil, scheduledAt: nil, at: Date(), by: env.settings.authorName)
                    }
                }
            }
            DoseHistorySection(medication: medication)
            Section { MedicalDisclaimer() }
            if env.canWrite(medication) {
                Section {
                    Button("약 삭제", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .navigationTitle(medication.name ?? "")
        .toolbar {
            if env.canWrite(medication) { Button("편집") { editing = true } }
        }
        .sheet(isPresented: $editing) { MedicationEditorView(medication: medication) }
        .confirmationDialog("이 약을 삭제할까요?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("삭제", role: .destructive) {
                try? env.medications.softDelete(medication)
                dismiss()
            }
        } message: {
            Text("알림이 멈추고, 투약 기록은 타임라인에 남아요. 휴지통에서 30일 동안 복구할 수 있어요.")
        }
    }
}

/// 최근 30일 날짜별 완료율. 누락은 아이콘 + 텍스트로 표시한다.
struct DoseHistorySection: View {
    @ObservedObject var medication: CDMedication

    var body: some View {
        DoseAgendaReader(petIDs: medication.pet?.id.map { [$0] }, interval: Self.interval) { entries in
            let mine = entries.filter { $0.medication == medication && $0.item.scheduledAt <= Date() }
            let days = Dictionary(grouping: mine) { Calendar.current.startOfDay(for: $0.item.scheduledAt) }
            if !days.isEmpty {
                Section("최근 30일") {
                    let done = mine.filter { $0.item.state == .done }.count
                    LabeledContent("완료율", value: "\(mine.isEmpty ? 0 : done * 100 / mine.count)%")
                    ForEach(days.keys.sorted(by: >), id: \.self) { day in
                        let items = days[day] ?? []
                        let dayDone = items.filter { $0.item.state == .done }.count
                        let missed = items.filter { $0.item.state == .late }.count
                        HStack {
                            Text(day, format: .dateTime.month().day().weekday())
                            Spacer()
                            if missed > 0 {
                                StatusLabel(text: "누락 \(missed)", systemImage: "exclamationmark.triangle.fill", tone: .warning)
                            }
                            Text("\(dayDone)/\(items.count)").foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    static var interval: DateInterval {
        let end = DoseAgenda.today().end
        return DateInterval(start: end.addingTimeInterval(-30 * 86_400), end: end)
    }
}
