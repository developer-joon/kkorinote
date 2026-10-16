import BackgroundTasks
import CloudKit
import UIKit
import KkoriPersistence
import SwiftUI

@main
struct KkoriNoteApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var env = AppEnvironment.shared
    @Environment(\.scenePhase) private var scenePhase

    nonisolated static let refreshTaskID = "ai.breadlab.kkorinote.refresh"

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(env)
                .environment(\.managedObjectContext, env.context)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task { await env.didBecomeActive() }
            case .background:
                Self.scheduleRefresh()
            default:
                break
            }
        }
        // 앱을 오래 열지 않아도 알림이 끊기지 않도록 하루 한 번 백그라운드에서 다시 등록한다.
        .backgroundTask(.appRefresh(Self.refreshTaskID)) {
            Self.scheduleRefresh()
            await env.notifications.reschedule()
        }
    }

    nonisolated static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date().addingTimeInterval(12 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }
}

extension AppEnvironment {
    /// 앱 전체에서 하나. 공유 초대 수락(scene delegate)에서도 같은 인스턴스를 쓴다.
    static let shared = AppEnvironment.live()
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }
}

/// iCloud 공유 초대 링크 수락 (UF-06).
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            Task { await AppEnvironment.shared.acceptShare(metadata) }
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Task { await AppEnvironment.shared.acceptShare(cloudKitShareMetadata) }
    }
}
