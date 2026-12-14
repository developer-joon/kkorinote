import CoreData
import KkoriPersistence
import SwiftUI

/// 최상위: 온보딩이 끝나지 않았으면 온보딩, 아니면 탭 4개 (IA §1).
struct RootView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @State private var lock = AppLock()

    var body: some View {
        Group {
            if env.settings.onboardingStep != .done {
                OnboardingView()
            } else {
                MainTabView()
            }
        }
        .overlay {
            if lock.isLocked {
                LockScreen(lock: lock)
            } else if lock.isObscured {
                Color.screenBackground.overlay(Image(systemName: "pawprint.fill").font(.largeTitle).foregroundStyle(.tint)).ignoresSafeArea()
            }
        }
        .preferredColorScheme(env.settings.theme == "light" ? .light : env.settings.theme == "dark" ? .dark : nil)
        .environment(\.calendar, {
            var calendar = Calendar.current
            if env.settings.firstWeekday > 0 { calendar.firstWeekday = env.settings.firstWeekday }
            return calendar
        }())
        .onAppear { lock.lockOnLaunch(enabled: env.settings.appLockEnabled) }
        .onChange(of: scenePhase) { _, phase in lock.sceneChanged(to: phase, enabled: env.settings.appLockEnabled) }
        .task { if lock.isLocked { await lock.unlock() } }
        .toasts(env.toasts)
        .alert(env.shareAcceptanceMessage ?? "", isPresented: Binding(get: { env.shareAcceptanceMessage != nil }, set: { if !$0 { env.shareAcceptanceMessage = nil } })) {
            Button("확인") {}
        }
        .alert("iCloud 계정이 바뀌었어요", isPresented: Binding(get: { env.sync.showsAccountChangeAlert }, set: { env.sync.showsAccountChangeAlert = $0 })) {
            Button("전체 데이터 내보내기") { env.showingDataSettings = true }
            Button("확인", role: .cancel) {}
        } message: {
            Text("이전 계정의 기록은 새 계정과 섞이지 않아요. 지금 이 기기의 기록을 따로 보관하려면 설정 > 데이터에서 전체 데이터를 내보내 주세요.")
        }
        .sheet(isPresented: Binding(get: { env.showingDataSettings }, set: { env.showingDataSettings = $0 })) {
            NavigationStack {
                DataSettingsView()
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { env.showingDataSettings = false } } }
            }
        }
        .sheet(item: Binding(get: { env.notifications.pendingRoute }, set: { env.notifications.pendingRoute = $0 })) { link in
            DeepLinkView(link: link)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if let due = env.deletionDueDate {
                    DeletionPendingBanner(due: due)
                }
                if !env.network.isOnline, env.settings.onboardingStep == .done {
                    OfflineBanner()
                }
            }
        }
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("홈", systemImage: "house.fill") { HomeView() }
            Tab("타임라인", systemImage: "list.bullet.rectangle") { TimelineScreen() }
            Tab("건강", systemImage: "heart.text.square.fill") { HealthHubView() }
            Tab("더보기", systemImage: "ellipsis.circle.fill") { MoreView() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .fontDesign(.rounded)
    }
}

/// 알림을 탭했을 때 여는 화면.
struct DeepLinkView: View {
    let link: DeepLink
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch link {
                case .medication(let id):
                    if let medication = fetch(CDMedication.self, id: id) { MedicationDetailView(medication: medication) } else { missing }
                case .entry(let id):
                    if let entry = fetch(CDEntry.self, id: id) { EntryDetailView(entry: entry) } else { missing }
                case .appointment(let id):
                    if let appointment = fetch(CDAppointment.self, id: id) { AppointmentDetailView(appointment: appointment) } else { missing }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
        }
    }

    private var missing: some View {
        ContentUnavailableView("항목을 찾을 수 없어요", systemImage: "questionmark.folder", description: Text("삭제되었거나 아직 동기화되지 않았어요."))
    }

    private func fetch<T: NSManagedObject>(_ type: T.Type, id: UUID) -> T? {
        let request = NSFetchRequest<T>(entityName: String(describing: type))
        request.predicate = NSPredicate(format: "id == %@ AND deletedAt == nil", id as CVarArg)
        request.fetchLimit = 1
        return try? env.context.fetch(request).first
    }
}
