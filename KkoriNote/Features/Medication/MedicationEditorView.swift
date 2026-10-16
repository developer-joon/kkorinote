import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 약·영양제 추가/편집 (S-42). 용량·횟수는 입력값 그대로 저장하며 제안하지 않는다 (FR-MED-10).
struct MedicationEditorView: View {
    let medication: CDMedication?
    var initialPetID: UUID?

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>

    @State private var petID: UUID?
    @State private var name = ""
    @State private var type: MedicationType = .medicine
    @State private var amount: Double? = 1
    @State private var unit = String(localized: "정")
    @State private var route: MedicationRoute = .oral
    @State private var startDate = Date()
    @State private var hasEndDate = false
    @State private var endDate = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var note = ""
    @State private var schedule = ScheduleDraft()
    @State private var tracksStock = false
    @State private var stock: Double?
    @State private var refillDays = 7
    @State private var showPrimer = false
    @State private var errorMessage: String?
    @State private var didLoad = false

    private static let units = ["정", "캡슐", "ml", "mg", "방울", "포", "회"]

    var body: some View {
        NavigationStack {
            Form {
                if medication == nil, writablePets.count > 1 {
                    Picker("반려동물", selection: $petID) {
                        ForEach(writablePets) { Text($0.displayName).tag(Optional($0.id)) }
                    }
                }
                Section("약 정보") {
                    TextField("이름", text: $name)
                    Picker("종류", selection: $type) {
                        ForEach(MedicationType.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    HStack {
                        TextField("1회 용량", value: $amount, format: .number).keyboardType(.decimalPad)
                        Picker("단위", selection: $unit) {
                            ForEach(Self.units.map { String(localized: String.LocalizationValue($0)) }, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                    }
                    Picker("방법", selection: $route) {
                        ForEach(MedicationRoute.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                Section("기간") {
                    DatePicker("시작일", selection: $startDate, displayedComponents: .date)
                    Toggle("종료일", isOn: $hasEndDate.animation())
                    if hasEndDate {
                        DatePicker("종료일", selection: $endDate, in: startDate..., displayedComponents: .date)
                    }
                }
                ScheduleBuilder(draft: $schedule)
                Section {
                    Toggle("재고 관리", isOn: $tracksStock.animation())
                    if tracksStock {
                        LabeledContent("남은 수량") {
                            TextField("0", value: $stock, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        }
                        Stepper(String(localized: "\(refillDays)일 남으면 알림"), value: $refillDays, in: 1...60)
                    }
                } footer: {
                    if tracksStock && env.entitlement != .pro {
                        Text("리필 알림은 Pro 기능이에요. 남은 일수는 무료로 볼 수 있어요.")
                    }
                }
                Section("메모") {
                    TextField("처방 병원, 주의사항 등 (선택)", text: $note, axis: .vertical)
                }
                Section { MedicalDisclaimer() }
            }
            .navigationTitle(medication == nil ? "약 추가" : "약 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save).disabled(!isValid)
                }
            }
            .alert("저장하지 못했어요", isPresented: .constant(errorMessage != nil)) {
                Button("확인") { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
            .sheet(isPresented: $showPrimer, onDismiss: { dismiss() }) {
                NotificationPrimer()
            }
            .onAppear(perform: load)
        }
    }

    private var writablePets: [CDPet] { pets.filter { $0.status == .active && env.canWrite($0) } }

    private var isValid: Bool {
        name.nilIfBlank != nil && (amount ?? 0) > 0 && schedule.rule != nil && (medication != nil || petID != nil)
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        guard let medication else {
            petID = initialPetID ?? env.settings.selectedPetID ?? writablePets.first?.id
            if !writablePets.contains(where: { $0.id == petID }) { petID = writablePets.first?.id }
            return
        }
        petID = medication.pet?.id
        name = medication.name ?? ""
        type = medication.type
        amount = medication.doseAmount
        unit = medication.doseUnit ?? unit
        route = medication.route
        startDate = medication.startDate.flatMap(LocalDate.init(isoString:))?.startOfDay(in: .current) ?? Date()
        if let end = medication.endDate.flatMap(LocalDate.init(isoString:)) {
            hasEndDate = true
            endDate = end.startOfDay(in: .current)
        }
        note = medication.note ?? ""
        tracksStock = medication.tracksStock
        stock = medication.tracksStock ? medication.stockQuantity : nil
        refillDays = Int(medication.refillAlertDays)
        if let current = medication.currentSchedule(), let rule = current.decodedRule {
            schedule = ScheduleDraft(rule: rule, offsets: current.reminderOffsetMinutes)
        }
    }

    private func save() {
        guard let rule = schedule.rule, let amount else { return }
        let start = LocalDate(startDate, in: .current)
        let end = hasEndDate ? LocalDate(endDate, in: .current) : nil
        let offsets = schedule.reminderOffsets.sorted()
        do {
            if let medication {
                medication.name = name.nilIfBlank
                medication.typeRaw = type.rawValue
                medication.doseAmount = amount
                medication.doseUnit = unit
                medication.routeRaw = route.rawValue
                medication.startDate = start.isoString
                medication.endDate = end?.isoString
                medication.note = note.nilIfBlank
                applyStock(to: medication)
                try env.medications.saveEdits(medication)
                try updateSchedule(of: medication, rule: rule, end: end, offsets: offsets)
            } else {
                guard let petID else { return }
                let created = try env.medications.create(
                    petID: petID, name: name, type: type, doseAmount: amount, doseUnit: unit, route: route,
                    startDate: start, endDate: end, note: note.nilIfBlank)
                applyStock(to: created)
                try env.medications.saveEdits(created)
                try env.medications.addSchedule(to: created, rule: rule, startDate: start, endDate: end, reminderOffsets: offsets)
            }
            if rule != .asNeeded, env.notifications.authorization == .notDetermined {
                showPrimer = true
            } else {
                dismiss()
            }
        } catch PersistenceError.readOnly {
            errorMessage = String(localized: "보기만 가능하도록 공유된 반려동물이에요.")
        } catch {
            errorMessage = String(localized: "입력값을 확인해 주세요.")
        }
    }

    private func applyStock(to medication: CDMedication) {
        medication.tracksStock = tracksStock
        medication.stockQuantity = tracksStock ? (stock ?? 0) : 0
        medication.refillAlertDays = Int64(refillDays)
    }

    /// 규칙이 바뀌었으면 오늘부터 새 일정으로 교체하고, 알림 설정·종료일만 바뀌었으면 현재 일정을 고친다 (FR-MED-11).
    private func updateSchedule(of medication: CDMedication, rule: RecurrenceRule, end: LocalDate?, offsets: [Int]) throws {
        guard let current = medication.currentSchedule() else {
            try env.medications.addSchedule(to: medication, rule: rule, startDate: LocalDate(startDate, in: .current), endDate: end, reminderOffsets: offsets)
            return
        }
        if current.decodedRule == rule {
            current.reminderOffsetMinutes = offsets
            current.endDate = end?.isoString
            try env.medications.saveEdits(medication)
        } else {
            let today = LocalDate(Date(), in: medication.pet?.homeTimeZone ?? .current)
            let start = max(today, LocalDate(startDate, in: .current))
            try env.medications.replaceSchedule(current, rule: rule, effectiveFrom: start, endDate: end, reminderOffsets: offsets)
        }
    }
}

/// 알림 권한 요청 전 이유 설명 (UF-03, FR-ONB-05).
struct NotificationPrimer: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Spacing.xl) {
            Image(systemName: "bell.badge.fill").font(.system(size: 56)).foregroundStyle(.tint)
            Text("투약 시간을 알려드릴까요?").font(.title2.bold())
            Text("알림에서 바로 '투약 완료'를 누를 수 있어요. 함께 돌보는 사람이 먼저 완료하면 알림을 정리해 드려요.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("알림 받기") {
                Task {
                    await env.notifications.requestAuthorization()
                    dismiss()
                }
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            Button("나중에") { dismiss() }.frame(minHeight: minimumTapTarget)
        }
        .padding(Spacing.xl)
        .presentationDetents([.medium])
    }
}
