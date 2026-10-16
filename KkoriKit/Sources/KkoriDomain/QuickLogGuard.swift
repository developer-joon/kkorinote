import Foundation

/// 같은 반려동물·같은 유형을 짧은 시간에 다시 빠른 기록하면 확인을 받는다 (FR-ENT-06).
public enum QuickLogGuard {
    public static func needsConfirmation(lastLoggedAt: Date?, now: Date, window: TimeInterval = 60) -> Bool {
        guard let lastLoggedAt else { return false }
        return now.timeIntervalSince(lastLoggedAt) < window
    }
}
