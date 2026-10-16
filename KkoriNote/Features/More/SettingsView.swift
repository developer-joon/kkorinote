import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 설정 (S-91).
struct SettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var versionTaps = 0
    @State private var showingDemo = false

    var body: some View {
        @Bindable var settings = env.settings
        List {
            Section {
                TextField("내 이름", text: $settings.caregiverName)
            } header: {
                Text("나")
            } footer: {
                Text("기록 작성자로 표시돼요. 함께 돌보는 사람에게 보여요.")
            }
            Section {
                NavigationLink("알림") { NotificationSettingsView() }
                Toggle("앱 잠금 (Face ID)", isOn: $settings.appLockEnabled)
            } footer: {
                Text("앱 잠금을 켜면 앱을 열 때와 앱 전환 화면에서 기록을 가려요.")
            }
            Section("표시") {
                Picker("체중 단위", selection: $settings.weightUnit) {
                    ForEach(WeightUnit.allCases, id: \.self) { Text($0.symbol).tag($0) }
                }
                Picker("테마", selection: $settings.theme) {
                    Text("시스템 설정").tag("system")
                    Text("라이트").tag("light")
                    Text("다크").tag("dark")
                }
                Picker("주 시작 요일", selection: $settings.firstWeekday) {
                    Text("지역 설정").tag(0)
                    Text("일요일").tag(1)
                    Text("월요일").tag(2)
                }
            }
            Section {
                Toggle("첨부 사진 원본 보관", isOn: $settings.keepOriginalPhotos)
            } header: {
                Text("사진")
            } footer: {
                Text("끄면 사진을 긴 변 2048px로 줄여 iCloud 용량을 아껴요. 위치 정보는 항상 지워져요.")
            }
            Section("데이터") {
                LabeledContent("저장 위치", value: env.iCloudAvailable ? String(localized: "이 기기 + iCloud") : String(localized: "이 기기만"))
                NavigationLink("동기화 상태") { SyncStatusView() }
                NavigationLink("내보내기·삭제·휴지통") { DataSettingsView() }
            }
            Section {
                Toggle("사용 통계 보내기", isOn: $settings.analyticsEnabled)
                if env.ai.hasConsent {
                    Button("AI 데이터 전송 동의 철회") { env.ai.withdrawConsent() }
                }
                LabeledContent("광고", value: env.entitlement == .pro ? String(localized: "없음 (Pro)") : String(localized: "맞춤형 아님 · 추적 안 함"))
            } header: {
                Text("개인정보")
            } footer: {
                Text("익명 사용 통계만 보내며 반려동물 이름, 약 이름, 메모는 보내지 않아요.")
            }
            Section {
                AdBanner(placement: .settings)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            Section("정보") {
                Link("개인정보처리방침", destination: AppLinks.privacyPolicy)
                Link("이용약관", destination: AppLinks.terms)
                Link("고객지원", destination: AppLinks.support)
                LabeledContent("버전", value: Bundle.main.versionDescription)
                    .contentShape(.rect)
                    .onTapGesture {
                        versionTaps += 1
                        if versionTaps >= 5 { showingDemo = true }
                    }
                NavigationLink("오픈소스 고지") { OpenSourceNoticesView() }
            }
        }
        .navigationTitle("설정")
        .confirmationDialog("심사용 데모 데이터", isPresented: $showingDemo, titleVisibility: .visible) {
            Button("데모 데이터 불러오기") {
                versionTaps = 0
                try? DemoData.load(into: env)
            }
        } message: {
            Text("'데모'가 붙은 반려동물 2마리와 90일치 기록을 만들어요. 반려동물 관리에서 삭제할 수 있어요.")
        }
    }
}

/// 휴지통 (S-93, FR-SET-09). 30일이 지나면 영구 삭제된다.
struct TrashView: View {
    @Environment(AppEnvironment.self) private var env
    @FetchRequest(fetchRequest: TrashRepository.deletedPetsRequest()) private var pets: FetchedResults<CDPet>
    @FetchRequest(fetchRequest: TrashRepository.deletedEntriesRequest()) private var entries: FetchedResults<CDEntry>

    var body: some View {
        List {
            if !pets.isEmpty {
                Section("반려동물") {
                    ForEach(pets) { pet in
                        row(title: pet.displayName, deletedAt: pet.deletedAt) {
                            try? env.pets.restore(pet)
                        } delete: {
                            try? env.trash.deletePermanently(pet)
                        }
                    }
                }
            }
            if !entries.isEmpty {
                Section("기록") {
                    ForEach(entries) { entry in
                        row(title: "\(entry.pet?.displayName ?? "") · \(entry.kind?.title ?? "")", deletedAt: entry.deletedAt) {
                            try? env.entries.restore(entry)
                        } delete: {
                            try? env.trash.deletePermanently(entry)
                        }
                    }
                }
            }
        }
        .overlay {
            if pets.isEmpty && entries.isEmpty {
                EmptyStateView(title: "휴지통이 비어 있어요", message: "삭제한 항목은 30일 동안 여기에서 복구할 수 있어요.")
            }
        }
        .navigationTitle("휴지통")
        .onAppear { try? env.trash.purge() }
    }

    private func row(title: String, deletedAt: Date?, restore: @escaping () -> Void, delete: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
            if let deletedAt {
                let purgeDate = deletedAt.addingTimeInterval(Double(TrashRepository.retentionDays) * 86_400)
                Text("\(purgeDate.formatted(date: .abbreviated, time: .omitted))에 영구 삭제").font(.caption).foregroundStyle(.secondary)
            }
        }
        .swipeActions {
            Button("영구 삭제", role: .destructive, action: delete)
            Button("복구", action: restore).tint(.accentColor)
        }
    }
}

extension Bundle {
    var versionDescription: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "-"
        return "\(version) (\(build))"
    }
}

/// 오픈소스 고지 (FR-SET-08). 앱에 포함된 서드파티 라이브러리 목록.
struct OpenSourceNoticesView: View {
    var body: some View {
        List {
            #if canImport(GoogleMobileAds)
            Section("Google Mobile Ads SDK") {
                Text("Copyright Google LLC. Google Mobile Ads SDK 이용약관을 따릅니다.")
            }
            #else
            Section {
                Text("꼬리노트 앱은 Apple 시스템 프레임워크 외의 서드파티 라이브러리를 포함하지 않아요.")
                    .foregroundStyle(.secondary)
            }
            #endif
        }
        .navigationTitle("오픈소스 고지")
    }
}
