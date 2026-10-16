import CoreData
import KkoriDomain
import KkoriPersistence
import PhotosUI
import SwiftUI

/// 온보딩 (S-01~S-04, UF-01). 단계마다 저장해 중단 후 재개한다. 권한은 여기서 요청하지 않는다 (FR-ONB-05).
struct OnboardingView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let settings = env.settings
        NavigationStack {
            Group {
                switch settings.onboardingStep {
                case .intro: IntroStep {
                    Analytics.markInstall()
                    Analytics.track(.onboardingStarted)
                    settings.onboardingStep = .privacy
                }
                case .privacy: PrivacyStep { settings.onboardingStep = .petBasics }
                case .petBasics: PetBasicsStep()
                case .petPhoto: PetPhotoStep()
                case .petDetails: PetDetailsStep()
                case .consent, .done: ConsentStep()
                }
            }
            .animation(.default, value: settings.onboardingStep)
            .padding(Spacing.xl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.screenBackground)
        }
    }
}

private struct StepLayout<Content: View, Footer: View>: View {
    let title: LocalizedStringKey
    var message: LocalizedStringKey?
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    Text(title).font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true)
                    if let message {
                        Text(message).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: Spacing.s) { footer }
        }
    }
}

private struct IntroStep: View {
    let next: () -> Void

    var body: some View {
        StepLayout(title: "우리 아이의 하루를\n빠짐없이 기록해요") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                feature("hand.tap.fill", "식사·산책·배변을 한 번의 탭으로")
                feature("pills.fill", "투약·예방접종 알림과 기록")
                feature("person.2.fill", "가족과 함께 돌보고 병원에 리포트로 보여주기")
            }
            .padding(.top, Spacing.l)
        } footer: {
            Button("시작하기", action: next).buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
        }
    }

    private func feature(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label { Text(text).font(.title3) } icon: { Image(systemName: symbol).foregroundStyle(.tint).frame(width: 32) }
    }
}

private struct PrivacyStep: View {
    let next: () -> Void

    var body: some View {
        StepLayout(title: "기록은 당신의 것이에요") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Label("기록은 이 기기와 내 iCloud에만 저장돼요.", systemImage: "icloud.fill")
                Label("건강 기록을 광고에 사용하지 않아요.", systemImage: "hand.raised.fill")
                Label("언제든 전체 내보내기와 삭제를 할 수 있어요.", systemImage: "square.and.arrow.up.fill")
                Label("꼬리노트는 기록 도구이며 진단이나 치료를 대신하지 않아요.", systemImage: "cross.case.fill")
            }
            .font(.body)
            HStack(spacing: Spacing.l) {
                Link("개인정보처리방침", destination: AppLinks.privacyPolicy)
                Link("이용약관", destination: AppLinks.terms)
            }
            .font(.footnote)
            .padding(.top, Spacing.l)
        } footer: {
            Button("다음", action: next).buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
        }
    }
}

private struct PetBasicsStep: View {
    @Environment(AppEnvironment.self) private var env
    @State private var name = ""
    @State private var species: Species = .dog
    @State private var error: String?

    var body: some View {
        StepLayout(title: "어떤 아이와 함께하나요?", message: "이름과 종류만 있으면 시작할 수 있어요.") {
            TextField("이름", text: $name)
                .font(.title3)
                .padding(Spacing.m)
                .background(Color.cardBackground, in: .rect(cornerRadius: Radius.chip))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Spacing.s)], spacing: Spacing.s) {
                ForEach(Species.allCases, id: \.self) { option in
                    Button { species = option } label: {
                        VStack(spacing: Spacing.xs) {
                            Image(systemName: option.symbolName).font(.title2)
                            Text(option.title).font(.subheadline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .background(species == option ? Color.accentColor.opacity(0.18) : Color.cardBackground, in: .rect(cornerRadius: Radius.chip))
                        .overlay(RoundedRectangle(cornerRadius: Radius.chip).strokeBorder(species == option ? Color.accentColor : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(species == option ? .isSelected : [])
                }
            }
            if let error { Text(error).foregroundStyle(.red).font(.footnote) }
        } footer: {
            Button("다음") { create() }
                .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
                .disabled(name.nilIfBlank == nil)
            Button("나중에 등록할게요") { env.settings.onboardingStep = .consent }
                .frame(minHeight: minimumTapTarget)
        }
        .onAppear(perform: restore)
    }

    /// 이미 만든 반려동물이 있으면(뒤로 왔거나 재개) 그 값을 보여준다.
    private func restore() {
        guard let id = env.settings.onboardingPetID, let pet = try? env.pets.pet(id: id) else { return }
        name = pet.name ?? ""
        species = pet.species
    }

    private func create() {
        do {
            if let id = env.settings.onboardingPetID, let pet = try env.pets.pet(id: id) {
                pet.name = name
                pet.species = species
                try env.pets.saveEdits(pet)
            } else {
                let pet = try env.pets.create(name: name, species: species, homeTimeZone: .current)
                env.settings.onboardingPetID = pet.id
                env.settings.selectedPetID = pet.id
                Analytics.track(.petCreated)
            }
            env.settings.onboardingStep = .petPhoto
        } catch {
            self.error = String(localized: "이름은 1~30자로 입력해 주세요.")
        }
    }
}

private struct PetPhotoStep: View {
    @Environment(AppEnvironment.self) private var env
    @State private var item: PhotosPickerItem?
    @State private var picking = false
    @State private var photo: Data?

    var body: some View {
        StepLayout(title: "사진을 추가할까요?", message: "나중에 프로필에서 바꿀 수 있어요.") {
            HStack {
                Spacer()
                Button { picking = true } label: {
                    Group {
                        if let photo, let image = UIImage(data: photo) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            Image(systemName: "camera.fill").font(.largeTitle).foregroundStyle(.tint)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Color.accentColor.opacity(0.15))
                        }
                    }
                    .frame(width: 160, height: 160)
                    .clipShape(.circle)
                }
                .buttonStyle(.plain)
                .photosPicker(isPresented: $picking, selection: $item, matching: .images)
                .accessibilityLabel("사진 선택")
                Spacer()
            }
            .padding(.top, Spacing.xl)
        } footer: {
            Button("다음") { save() }
                .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
            Button("건너뛰기") { env.settings.onboardingStep = .petDetails }
                .frame(minHeight: minimumTapTarget)
        }
        .onChange(of: item) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                photo = await Task.detached { ImageProcessing.downscaled(data, maxPixel: 1024) }.value
            }
        }
    }

    private func save() {
        if let photo, let id = env.settings.onboardingPetID, let pet = try? env.pets.pet(id: id) {
            pet.photo = photo
            try? env.pets.saveEdits(pet)
        }
        env.settings.onboardingStep = .petDetails
    }
}

private struct PetDetailsStep: View {
    @Environment(AppEnvironment.self) private var env
    @State private var hasBirth = false
    @State private var birth = Date()
    @State private var estimated = false
    @State private var sex: Sex = .unknown

    var body: some View {
        StepLayout(title: "조금 더 알려 주세요", message: "모두 선택 사항이에요.") {
            VStack(spacing: Spacing.m) {
                Toggle("생일을 알아요", isOn: $hasBirth.animation())
                if hasBirth {
                    DatePicker("생일", selection: $birth, in: ...Date(), displayedComponents: .date)
                    Toggle("추정한 날짜예요", isOn: $estimated)
                }
                Picker("성별", selection: $sex) {
                    ForEach(Sex.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            .card()
        } footer: {
            Button("다음") { save() }
                .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
            Button("건너뛰기") { env.settings.onboardingStep = .consent }
                .frame(minHeight: minimumTapTarget)
        }
    }

    private func save() {
        if let id = env.settings.onboardingPetID, let pet = try? env.pets.pet(id: id) {
            pet.birthLocalDate = hasBirth ? LocalDate(birth, in: .current) : nil
            pet.birthDateEstimated = hasBirth && estimated
            pet.sex = sex
            try? env.pets.saveEdits(pet)
        }
        env.settings.onboardingStep = .consent
    }
}

/// 분석 동의와 광고 안내를 분리해 제시한다 (FR-ONB-06). 분석은 기본 꺼짐.
private struct ConsentStep: View {
    @Environment(AppEnvironment.self) private var env
    @State private var analytics = false

    var body: some View {
        StepLayout(title: "마지막으로", message: "언제든 설정에서 바꿀 수 있어요.") {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Toggle(isOn: $analytics) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("앱 개선을 위한 사용 통계 보내기")
                        Text("어떤 화면을 썼는지 같은 익명 통계만 보내요. 반려동물 이름, 약 이름, 메모는 보내지 않아요.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Label("광고 안내", systemImage: "rectangle.on.rectangle")
                    Text("무료 버전에는 설정과 반려동물 목록 화면에만 맞춤형이 아닌 광고가 보여요. 건강 기록은 광고에 사용하지 않아요.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if !env.iCloudAvailable {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Label("iCloud 안내", systemImage: "icloud.slash")
                        Text("iCloud에 로그인하면 기기 간 동기화와 가족 공유를 쓸 수 있어요. 지금은 이 기기에만 저장돼요.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .card()
        } footer: {
            Button("꼬리노트 시작하기") {
                env.settings.analyticsEnabled = analytics
                env.settings.onboardingPetID = nil
                env.settings.onboardingStep = .done
                Analytics.track(.onboardingCompleted)
            }
            .buttonStyle(.borderedProminent).controlSize(.large).frame(maxWidth: .infinity)
        }
    }
}
