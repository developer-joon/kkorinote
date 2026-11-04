import Foundation

/// 앱 안의 광고 제거 안내 빈도 (ADR-0007). 사용자를 귀찮게 하지 않도록 30일에 한 번까지만 보여준다.
public enum RemoveAdsPrompt {
    public static let intervalDays = 30

    public static func shouldShow(lastShownAt: Date?, now: Date) -> Bool {
        guard let lastShownAt else { return true }
        return now.timeIntervalSince(lastShownAt) >= Double(intervalDays) * 86_400
    }
}
