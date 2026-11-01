import CoreData
import KkoriDomain
import KkoriPersistence
import PhotosUI
import SwiftUI

/// 반려동물 추가·편집 (S-63, FR-PET-01~05).
struct PetEditorView: View {
    let pet: CDPet?
    var onCreated: ((CDPet) -> Void)?

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var species: Species = .dog
    @State private var speciesOther = ""
    @State private var breed = ""
    @State private var sex: Sex = .unknown
    @State private var neuter: NeuterStatus = .unknown
    @State private var hasBirthDate = false
    @State private var birthDate = Date()
    @State private var birthEstimated = false
    @State private var hasAdoptionDate = false
    @State private var adoptionDate = Date()
    @State private var photo: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var pickingPhoto = false
    @State private var allergies = ""
    @State private var conditions = ""
    @State private var cautions = ""
    @State private var registrationNumber = ""
    @State private var microchipNumber = ""
    @State private var insuranceInfo = ""
    @State private var heatTracking = false
    @State private var timeZoneID = TimeZone.current.identifier
    @State private var primaryProviderID: UUID?
    @State private var errorMessage: String?
    @State private var didLoad = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        Button { pickingPhoto = true } label: {
                            VStack(spacing: Spacing.s) {
                                avatar
                                Text(photo == nil ? "사진 추가" : "사진 변경").font(.footnote)
                            }
                        }
                        .buttonStyle(.plain)
                        .photosPicker(isPresented: $pickingPhoto, selection: $photoItem, matching: .images)
                        Spacer()
                    }
                    if photo != nil {
                        Button("사진 삭제", role: .destructive) { photo = nil }
                    }
                }
                Section("기본 정보") {
                    TextField("이름", text: $name)
                        .textContentType(.name)
                    Picker("종류", selection: $species) {
                        ForEach(Species.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    if species == .other {
                        TextField("어떤 동물인가요?", text: $speciesOther)
                    }
                    TextField("품종 (선택)", text: $breed)
                    Picker("성별", selection: $sex) {
                        ForEach(Sex.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("중성화", selection: $neuter) {
                        ForEach(NeuterStatus.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                Section("나이") {
                    Toggle("생일", isOn: $hasBirthDate.animation())
                    if hasBirthDate {
                        DatePicker("생일", selection: $birthDate, in: ...Date(), displayedComponents: .date)
                        Toggle("추정한 날짜예요", isOn: $birthEstimated)
                    }
                    Toggle("입양일", isOn: $hasAdoptionDate.animation())
                    if hasAdoptionDate {
                        DatePicker("입양일", selection: $adoptionDate, in: ...Date(), displayedComponents: .date)
                    }
                }
                Section {
                    TextField("알레르기 (쉼표로 구분)", text: $allergies, axis: .vertical)
                    TextField("지병 (쉼표로 구분)", text: $conditions, axis: .vertical)
                    TextField("주의사항 (쉼표로 구분)", text: $cautions, axis: .vertical)
                } header: {
                    Text("건강 메모")
                } footer: {
                    Text("병원 리포트에 포함할 수 있어요.")
                }
                Section {
                    TextField("동물등록번호", text: $registrationNumber)
                    TextField("마이크로칩 번호", text: $microchipNumber)
                    TextField("보험 정보", text: $insuranceInfo)
                } header: {
                    Text("식별 정보 (선택)")
                } footer: {
                    Text("식별 정보는 리포트와 공유에서 기본적으로 빠져요.")
                }
                if let pet {
                    let providers = (pet.providers ?? []).filter { $0.deletedAt == nil }.sorted { ($0.name ?? "") < ($1.name ?? "") }
                    if !providers.isEmpty {
                        Section {
                            Picker("주치의 병원", selection: $primaryProviderID) {
                                Text("선택 안 함").tag(UUID?.none)
                                ForEach(providers) { Text($0.name ?? "").tag($0.id) }
                            }
                        } footer: {
                            Text("병원 리포트 첫 장에 함께 표시돼요.")
                        }
                    }
                }
                Section {
                    Picker("사는 곳 시간대", selection: $timeZoneID) {
                        ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0).tag($0) }
                    }
                    if species == .dog || species == .cat || species == .rabbit || species == .other {
                        Toggle("발정·생리 기록 사용", isOn: $heatTracking)
                    }
                } header: {
                    Text("설정")
                } footer: {
                    Text("투약 시각은 반려동물이 사는 곳의 시간대를 기준으로 알려드려요.")
                }
            }
            .navigationTitle(pet == nil ? "반려동물 추가" : "프로필 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save).disabled(name.nilIfBlank == nil)
                }
            }
            .onChange(of: photoItem) { _, item in
                Task {
                    guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                    photo = await Task.detached { ImageProcessing.downscaled(data, maxPixel: 1024) }.value
                }
            }
            .alert("저장하지 못했어요", isPresented: .constant(errorMessage != nil)) {
                Button("확인") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear(perform: load)
        }
    }

    @ViewBuilder
    private var avatar: some View {
        if let photo, let image = UIImage(data: photo) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: 96, height: 96).clipShape(.circle)
        } else {
            Image(systemName: species.symbolName)
                .font(.system(size: 40))
                .foregroundStyle(.tint)
                .frame(width: 96, height: 96)
                .background(Color.accentColor.opacity(0.15), in: .circle)
        }
    }

    private func load() {
        guard !didLoad, let pet else { return }
        didLoad = true
        name = pet.name ?? ""
        species = pet.species
        speciesOther = pet.speciesOther ?? ""
        breed = pet.breed ?? ""
        sex = pet.sex
        neuter = pet.neuter
        if let birth = pet.birthLocalDate {
            hasBirthDate = true
            birthDate = birth.startOfDay(in: .current)
        }
        birthEstimated = pet.birthDateEstimated
        if let adoption = pet.adoptionDate.flatMap(LocalDate.init(isoString:)) {
            hasAdoptionDate = true
            adoptionDate = adoption.startOfDay(in: .current)
        }
        photo = pet.photo
        allergies = pet.allergyList.joined(separator: ", ")
        conditions = pet.conditionList.joined(separator: ", ")
        cautions = pet.cautionList.joined(separator: ", ")
        registrationNumber = pet.registrationNumber ?? ""
        microchipNumber = pet.microchipNumber ?? ""
        insuranceInfo = pet.insuranceInfo ?? ""
        heatTracking = pet.heatTrackingEnabled
        timeZoneID = pet.homeTimeZone.identifier
        primaryProviderID = pet.primaryProvider?.id
    }

    private func save() {
        do {
            let target: CDPet
            if let pet {
                target = pet
            } else {
                target = try env.pets.create(name: name, species: species, homeTimeZone: TimeZone(identifier: timeZoneID) ?? .current)
            }
            target.name = name
            target.species = species
            target.speciesOther = species == .other ? speciesOther.nilIfBlank : nil
            target.breed = breed.nilIfBlank
            target.sex = sex
            target.neuter = neuter
            target.birthLocalDate = hasBirthDate ? LocalDate(birthDate, in: .current) : nil
            target.birthDateEstimated = hasBirthDate && birthEstimated
            target.adoptionDate = hasAdoptionDate ? LocalDate(adoptionDate, in: .current).isoString : nil
            target.photo = photo
            target.allergyList = Self.split(allergies)
            target.conditionList = Self.split(conditions)
            target.cautionList = Self.split(cautions)
            target.registrationNumber = registrationNumber.nilIfBlank
            target.microchipNumber = microchipNumber.nilIfBlank
            target.insuranceInfo = insuranceInfo.nilIfBlank
            target.heatTrackingEnabled = heatTracking
            target.homeTimeZoneID = timeZoneID
            try env.pets.saveEdits(target)
            if pet != nil, primaryProviderID != target.primaryProvider?.id {
                // 편집 중에 병원이 삭제됐으면(다른 기기 동기화 등) 지정을 해제한다.
                let provider = (target.providers ?? []).first { $0.id == primaryProviderID && $0.deletedAt == nil }
                try env.pets.setPrimaryProvider(provider, for: target)
            }
            if pet == nil {
                Analytics.track(.petCreated)
                env.settings.selectedPetID = target.id
                onCreated?(target)
            }
            dismiss()
        } catch PersistenceError.readOnly {
            errorMessage = String(localized: "보기만 가능하도록 공유된 반려동물이에요.")
        } catch PersistenceError.invalidInput("name") {
            errorMessage = String(localized: "이름은 1~30자로 입력해 주세요.")
        } catch {
            errorMessage = String(localized: "잠시 후 다시 시도해 주세요.")
        }
    }

    static func split(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == "\n" }).map(String.init)
    }
}
