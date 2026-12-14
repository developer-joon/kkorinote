import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 반려동물 프로필 (S-62). 추모 모드에서는 판매·광고 문구를 보이지 않는다 (FR-PET-07).
struct PetProfileView: View {
    @ObservedObject var pet: CDPet
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var memorialSheet = false
    @State private var confirmEndMemorial = false
    @State private var deleteSheet = false

    var body: some View {
        List {
            Section {
                VStack(spacing: Spacing.m) {
                    PetAvatar(pet: pet, size: 112)
                    Text(pet.displayName).font(.title2.bold())
                    if pet.status == .memorial {
                        Label(pet.memorialText, systemImage: "sparkles").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            if !env.canWrite(pet) {
                Section { ReadOnlyBanner() }
            }
            Section("기본 정보") {
                LabeledContent("종류", value: pet.speciesOther ?? pet.species.title)
                if let breed = pet.breed { LabeledContent("품종", value: breed) }
                LabeledContent("성별", value: pet.sex.title)
                LabeledContent("중성화", value: pet.neuter.title)
                if let birth = pet.birthLocalDate {
                    LabeledContent("나이", value: PetAge.text(birth: birth, estimated: pet.birthDateEstimated))
                }
                if let adoption = pet.adoptionDate.flatMap(LocalDate.init(isoString:)) {
                    LabeledContent("입양일") { Text(adoption.startOfDay(in: .current), format: .dateTime.year().month().day()) }
                }
                LabeledContent("시간대", value: pet.homeTimeZone.identifier)
                if let provider = pet.primaryProvider {
                    LabeledContent("주치의", value: provider.name ?? "")
                }
            }
            if !pet.allergyList.isEmpty || !pet.conditionList.isEmpty || !pet.cautionList.isEmpty {
                Section("건강 메모") {
                    listRow("알레르기", pet.allergyList)
                    listRow("지병", pet.conditionList)
                    listRow("주의사항", pet.cautionList)
                }
            }
            if pet.registrationNumber != nil || pet.microchipNumber != nil || pet.insuranceInfo != nil {
                Section("식별 정보") {
                    if let value = pet.registrationNumber { LabeledContent("동물등록번호", value: value) }
                    if let value = pet.microchipNumber { LabeledContent("마이크로칩", value: value) }
                    if let value = pet.insuranceInfo { LabeledContent("보험", value: value) }
                }
            }
            Section {
                NavigationLink {
                    PetSharingView(pet: pet)
                } label: {
                    Label("함께 돌보기", systemImage: "person.2.fill")
                }
                NavigationLink {
                    TagManagerView(pet: pet)
                } label: {
                    Label("태그", systemImage: "number")
                }
            }
            if env.canWrite(pet) && env.sharing.role(for: pet) != .editor {
                Section {
                    if pet.status == .memorial {
                        Button("추모 모드 해제") { confirmEndMemorial = true }
                    } else {
                        Button("추모 모드로 전환") { memorialSheet = true }
                    }
                    Button("반려동물 삭제", role: .destructive) { deleteSheet = true }
                }
            }
        }
        .navigationTitle(pet.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if env.canWrite(pet) {
                Button("편집") { editing = true }
            }
        }
        .sheet(isPresented: $editing) { PetEditorView(pet: pet) }
        .sheet(isPresented: $memorialSheet) { MemorialSheet(pet: pet) }
        .sheet(isPresented: $deleteSheet) { DeletePetSheet(pet: pet) { dismiss() } }
        .confirmationDialog("추모 모드를 해제할까요?", isPresented: $confirmEndMemorial, titleVisibility: .visible) {
            Button("해제") { try? env.pets.endMemorial(pet) }
        } message: {
            Text("멈췄던 투약 일정과 알림이 다시 시작돼요. 필요 없는 약은 약 화면에서 종료해 주세요.")
        }
    }

    @ViewBuilder
    private func listRow(_ title: LocalizedStringKey, _ values: [String]) -> some View {
        if !values.isEmpty {
            LabeledContent(title, value: values.joined(separator: ", "))
        }
    }
}

/// 추모 모드 전환 (UF-10). 알림이 모두 멈추고 기록은 그대로 남는다.
struct MemorialSheet: View {
    @ObservedObject var pet: CDPet
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var hasDate = false
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("\(pet.displayName)의 모든 알림과 일정이 멈추고, 지금까지의 기록은 그대로 보관돼요. 언제든 다시 해제할 수 있어요.")
                }
                Section {
                    Toggle("날짜 기록", isOn: $hasDate.animation())
                    if hasDate {
                        DatePicker("날짜", selection: $date, in: ...Date(), displayedComponents: .date)
                    }
                }
            }
            .navigationTitle("추모 모드")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("전환") {
                        try? env.pets.setMemorial(pet, on: hasDate ? LocalDate(date, in: .current) : nil)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// 삭제 확인: 영향 범위를 숫자로 보여주고 이름을 다시 입력받는다 (FEATURE_SPEC §0.3).
struct DeletePetSheet: View {
    @ObservedObject var pet: CDPet
    let onDeleted: () -> Void
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var typedName = ""

    var body: some View {
        let impact = env.pets.impact(of: pet)
        NavigationStack {
            Form {
                Section {
                    Text("\(pet.displayName)의 기록 \(impact.entries)개, 약 \(impact.medications)개, 첨부 \(impact.attachments)개가 함께 삭제돼요.")
                    Text("휴지통에서 30일 동안 복구할 수 있고, 그 뒤에는 영구 삭제돼요.")
                        .foregroundStyle(.secondary)
                    if env.sharing.role(for: pet) == .owner {
                        Label("함께 돌보는 사람의 기기에서도 이 반려동물의 기록이 사라져요.", systemImage: "person.2.slash")
                            .foregroundStyle(.red)
                    }
                }
                Section("확인을 위해 이름을 입력해 주세요") {
                    TextField(pet.displayName, text: $typedName)
                }
                Section {
                    Button("반려동물 삭제", role: .destructive) {
                        try? env.pets.softDelete(pet)
                        dismiss()
                        onDeleted()
                    }
                    .disabled(typedName.trimmingCharacters(in: .whitespaces) != pet.displayName)
                }
            }
            .navigationTitle("반려동물 삭제")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } } }
        }
    }
}

extension CDPet {
    var memorialText: String {
        if let date = memorialDate.flatMap(LocalDate.init(isoString:)) {
            return String(localized: "\(date.startOfDay(in: .current).formatted(date: .long, time: .omitted)) 무지개다리를 건넜어요")
        }
        return String(localized: "무지개다리를 건넜어요")
    }
}
