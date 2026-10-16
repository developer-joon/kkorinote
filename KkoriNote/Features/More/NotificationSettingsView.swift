import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 알림 설정 (FR-NTF-06/07/10, FR-SET-02).
struct NotificationSettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.openURL) private var openURL
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>

    var body: some View {
        @Bindable var settings = env.settings
        List {
            Section {
                switch env.notifications.authorization {
                case .denied:
                    Label("알림이 꺼져 있어요", systemImage: "bell.slash")
                    Button("설정에서 켜기") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                case .notDetermined:
                    Button("알림 허용하기") { Task { await env.notifications.requestAuthorization() } }
                default:
                    Label("알림 사용 중", systemImage: "bell.badge")
                }
            }
            Section {
                Toggle("알림에 약 이름 보이기", isOn: $settings.showMedicationNamesInNotifications)
            } footer: {
                Text("끄면 잠금 화면과 위젯에 '콩이 투약 시간이에요'처럼 약 이름 없이 보여요.")
            }
            Section {
                ForEach(pets.filter { $0.status == .active }) { pet in
                    Toggle(pet.displayName, isOn: Binding(
                        get: { !settings.mutedPetIDs.contains(pet.id ?? UUID()) },
                        set: { on in
                            guard let id = pet.id else { return }
                            if on { settings.mutedPetIDs.remove(id) } else { settings.mutedPetIDs.insert(id) }
                        }))
                }
            } header: {
                Text("이 기기에서 알림 받기")
            } footer: {
                Text("함께 돌보는 사람마다 따로 정할 수 있어요. 끈 반려동물도 오늘 할 일에는 계속 보여요.")
            }
        }
        .navigationTitle("알림")
        .onChange(of: settings.showMedicationNamesInNotifications) { env.notifications.scheduleSoon() }
        .onChange(of: settings.mutedPetIDs) { env.notifications.scheduleSoon() }
        .task { await env.notifications.refreshAuthorization() }
    }
}
