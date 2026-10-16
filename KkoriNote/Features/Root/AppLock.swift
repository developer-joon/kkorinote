import LocalAuthentication
import Observation
import SwiftUI

/// 앱 잠금 (FR-SET-10). 켜져 있으면 백그라운드에서 돌아올 때 본인 확인을 받고, 앱 전환 화면에서는 내용을 가린다.
@Observable
final class AppLock {
    private(set) var isLocked = false
    private(set) var isObscured = false
    private var authenticating = false

    func sceneChanged(to phase: ScenePhase, enabled: Bool) {
        guard enabled else {
            isLocked = false
            isObscured = false
            return
        }
        switch phase {
        case .background:
            isLocked = true
            isObscured = true
        case .inactive:
            isObscured = true
        case .active:
            isObscured = false
            if isLocked { Task { await unlock() } }
        @unknown default:
            break
        }
    }

    func lockOnLaunch(enabled: Bool) {
        if enabled { isLocked = true }
    }

    func unlock() async {
        guard !authenticating else { return }
        authenticating = true
        defer { authenticating = false }
        let context = LAContext()
        var error: NSError?
        // 생체 인증이 없으면 기기 암호로 확인한다. 기기 잠금이 아예 없으면 잠그지 않는다.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            isLocked = false
            return
        }
        if (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "꼬리노트 기록을 보려면 본인 확인이 필요해요"))) == true {
            isLocked = false
        }
    }
}

struct LockScreen: View {
    let lock: AppLock

    var body: some View {
        VStack(spacing: Spacing.l) {
            Image(systemName: "lock.fill").font(.system(size: 48)).foregroundStyle(.tint)
            Text("꼬리노트가 잠겨 있어요").font(.title3.bold())
            Button("잠금 해제") { Task { await lock.unlock() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.screenBackground)
    }
}
