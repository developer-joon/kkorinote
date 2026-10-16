import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 병원 예약 추가·편집 (FR-VET-02). 기본 미리 알림 1시간·1일 전 (FR-NTF-02).
struct AppointmentEditorView: View {
    let appointment: CDAppointment?
    var initialPetID: UUID?
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>

    @State private var petID: UUID?
    @State private var type: EntryPayload.VisitType = .checkup
    @State private var title = ""
    @State private var date = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var providerID: UUID?
    @State private var repeatMonths = 0
    @State private var offsets: Set<Int> = [60, 1440]
    @State private var note = ""
    @State private var didLoad = false
    @State private var addingProvider = false

    static let offsetChoices = [0, 30, 60, 1440, 10080]

    var body: some View {
        NavigationStack {
            Form {
                if appointment == nil, writablePets.count > 1 {
                    Picker("반려동물", selection: $petID) {
                        ForEach(writablePets) { Text($0.displayName).tag(Optional($0.id)) }
                    }
                }
                Section {
                    Picker("종류", selection: $type) {
                        ForEach(EntryPayload.VisitType.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    TextField("제목 (선택)", text: $title)
                    DatePicker("일시", selection: $date)
                    ProviderPicker(petID: petID, selection: $providerID) { addingProvider = true }
                    Picker("반복", selection: $repeatMonths) {
                        Text("반복 안 함").tag(0)
                        ForEach([1, 3, 6, 12], id: \.self) { Text(String(localized: "\($0)개월마다")).tag($0) }
                    }
                }
                Section("알림") {
                    ForEach(Self.offsetChoices, id: \.self) { offset in
                        Toggle(offset == 0 ? String(localized: "정시") : String(localized: "\(NotificationService.offsetText(offset)) 전"),
                               isOn: Binding(get: { offsets.contains(offset) },
                                             set: { if $0 { offsets.insert(offset) } else { offsets.remove(offset) } }))
                    }
                }
                Section("메모") {
                    TextField("메모 (선택)", text: $note, axis: .vertical)
                }
            }
            .navigationTitle(appointment == nil ? "병원 예약" : "예약 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("저장", action: save).disabled(petID == nil) }
            }
            .sheet(isPresented: $addingProvider) {
                if let petID { ProviderEditorView(provider: nil, petID: petID) { providerID = $0.id } }
            }
            .onAppear(perform: load)
        }
    }

    private var writablePets: [CDPet] { pets.filter { $0.status == .active && env.canWrite($0) } }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        guard let appointment else {
            petID = initialPetID ?? env.settings.selectedPetID ?? writablePets.first?.id
            if !writablePets.contains(where: { $0.id == petID }) { petID = writablePets.first?.id }
            return
        }
        petID = appointment.pet?.id
        type = appointment.type
        title = appointment.title ?? ""
        date = appointment.scheduledAt ?? date
        providerID = appointment.provider?.id
        repeatMonths = Int(appointment.repeatMonths)
        offsets = Set(appointment.reminderOffsetMinutes)
        note = appointment.note ?? ""
    }

    private func save() {
        guard let petID else { return }
        if let appointment {
            appointment.type = type
            appointment.title = title.nilIfBlank
            appointment.scheduledAt = date
            appointment.provider = try? providerID.flatMap { try env.providers.provider(id: $0) }
            appointment.repeatMonths = Int64(repeatMonths)
            appointment.reminderOffsetMinutes = offsets.sorted()
            appointment.note = note.nilIfBlank
            try? env.appointments.saveEdits(appointment)
        } else {
            _ = try? env.appointments.create(petID: petID, type: type, title: title.nilIfBlank, at: date, providerID: providerID,
                                             repeatMonths: repeatMonths, reminderOffsets: offsets.sorted(), note: note.nilIfBlank)
        }
        if env.notifications.authorization == .notDetermined {
            Task { await env.notifications.requestAuthorization() }
        }
        dismiss()
    }
}

struct ProviderPicker: View {
    let petID: UUID?
    @Binding var selection: UUID?
    let onAdd: () -> Void
    @FetchRequest private var providers: FetchedResults<CDProvider>

    init(petID: UUID?, selection: Binding<UUID?>, onAdd: @escaping () -> Void) {
        self.petID = petID
        _selection = selection
        self.onAdd = onAdd
        _providers = FetchRequest(fetchRequest: ProviderRepository.providersRequest(petIDs: petID.map { [$0] } ?? []))
    }

    var body: some View {
        Picker("병원", selection: $selection) {
            Text("선택 안 함").tag(UUID?.none)
            ForEach(providers) { Text($0.name ?? "").tag($0.id) }
        }
        Button("병원 추가", systemImage: "plus", action: onAdd).disabled(petID == nil)
    }
}

/// 예약 상세: 방문 완료, 취소, 편집.
struct AppointmentDetailView: View {
    @ObservedObject var appointment: CDAppointment
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var completing = false
    @State private var confirmCancel = false

    var body: some View {
        List {
            Section {
                LabeledContent("반려동물", value: appointment.pet?.displayName ?? "")
                LabeledContent("종류", value: appointment.type.title)
                if let title = appointment.title { LabeledContent("제목", value: title) }
                LabeledContent("일시") { Text(appointment.scheduledAt ?? Date(), format: .dateTime) }
                if appointment.repeatMonths > 0 {
                    LabeledContent("반복", value: String(localized: "\(appointment.repeatMonths)개월마다"))
                }
                if let note = appointment.note { Text(note).foregroundStyle(.secondary) }
            }
            if let provider = appointment.provider {
                ProviderContactSection(provider: provider)
            }
            if env.canWrite(appointment), appointment.status == .scheduled {
                Section {
                    Button("방문 완료 기록", systemImage: "checkmark.circle") { completing = true }
                    Button("예약 취소", systemImage: "xmark.circle", role: .destructive) { confirmCancel = true }
                }
            }
        }
        .navigationTitle(appointment.title ?? appointment.type.title)
        .toolbar {
            if env.canWrite(appointment), appointment.status == .scheduled { Button("편집") { editing = true } }
        }
        .sheet(isPresented: $editing) { AppointmentEditorView(appointment: appointment) }
        .sheet(isPresented: $completing) { VisitCompletionSheet(appointment: appointment) { dismiss() } }
        .confirmationDialog("예약을 취소할까요?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("예약 취소", role: .destructive) {
                try? env.appointments.cancel(appointment)
                dismiss()
            }
        }
    }
}

/// 방문 완료 → 방문 기록 (FR-VET-03). 진단 내용은 보호자가 들은 대로 적는다.
struct VisitCompletionSheet: View {
    @ObservedObject var appointment: CDAppointment
    let onDone: () -> Void
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var form = EntryForm()
    @State private var date = Date()
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("방문 일시", selection: $date)
                EntryFields(kind: .vetVisit, form: $form)
                Section("메모") { TextField("메모 (선택)", text: $note, axis: .vertical) }
                Section { MedicalDisclaimer() }
            }
            .navigationTitle("방문 기록")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        if case .vetVisit(let visit) = form.payload(for: .vetVisit) {
                            _ = try? env.appointments.complete(appointment, visit: visit, note: note.nilIfBlank, author: env.settings.authorName, at: date)
                        }
                        dismiss()
                        onDone()
                    }
                }
            }
            .onAppear {
                form.visitType = appointment.type
                date = appointment.scheduledAt.map { min($0, Date()) } ?? Date()
            }
        }
    }
}

/// 자유 일정 추가 (구충, 사료 주문 등).
struct ReminderEditorView: View {
    var initialPetID: UUID?
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>
    @State private var petID: UUID?
    @State private var title = ""
    @State private var date = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
    @State private var rule: ReminderRepeat = .none
    @State private var offsets: Set<Int> = [0]

    var body: some View {
        NavigationStack {
            Form {
                if writablePets.count > 1 {
                    Picker("반려동물", selection: $petID) {
                        ForEach(writablePets) { Text($0.displayName).tag(Optional($0.id)) }
                    }
                }
                TextField("무엇을 할까요? (예: 심장사상충 약)", text: $title)
                DatePicker("일시", selection: $date)
                Picker("반복", selection: $rule) {
                    ForEach(ReminderRepeat.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Section("알림") {
                    ForEach([0, 60, 1440], id: \.self) { offset in
                        Toggle(offset == 0 ? String(localized: "정시") : String(localized: "\(NotificationService.offsetText(offset)) 전"),
                               isOn: Binding(get: { offsets.contains(offset) },
                                             set: { if $0 { offsets.insert(offset) } else { offsets.remove(offset) } }))
                    }
                }
            }
            .navigationTitle("자유 일정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        if let petID, let title = title.nilIfBlank {
                            _ = try? env.reminders.create(petID: petID, title: title, at: date, repeat: rule, reminderOffsets: offsets.sorted())
                            if env.notifications.authorization == .notDetermined {
                                Task { await env.notifications.requestAuthorization() }
                            }
                        }
                        dismiss()
                    }
                    .disabled(title.nilIfBlank == nil || petID == nil)
                }
            }
            .onAppear {
                petID = initialPetID ?? env.settings.selectedPetID ?? writablePets.first?.id
                if !writablePets.contains(where: { $0.id == petID }) { petID = writablePets.first?.id }
            }
        }
    }

    private var writablePets: [CDPet] { pets.filter { $0.status == .active && env.canWrite($0) } }
}
