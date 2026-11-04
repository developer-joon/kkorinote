import Foundation
import Testing
@testable import KkoriDomain

struct QuickLogGuardTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func confirmsWhenSameLogWithinSixtySeconds() {
        #expect(QuickLogGuard.needsConfirmation(lastLoggedAt: now.addingTimeInterval(-59), now: now))
    }

    @Test func noConfirmationAfterWindowOrWithoutHistory() {
        #expect(!QuickLogGuard.needsConfirmation(lastLoggedAt: now.addingTimeInterval(-61), now: now))
        #expect(!QuickLogGuard.needsConfirmation(lastLoggedAt: nil, now: now))
    }
}

struct RemoveAdsPromptTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func showsWhenNeverShown() {
        #expect(RemoveAdsPrompt.shouldShow(lastShownAt: nil, now: now))
    }

    @Test func staysHiddenWithinThirtyDays() {
        #expect(!RemoveAdsPrompt.shouldShow(lastShownAt: now.addingTimeInterval(-29 * 86_400), now: now))
    }

    @Test func showsAgainAfterThirtyDays() {
        #expect(RemoveAdsPrompt.shouldShow(lastShownAt: now.addingTimeInterval(-30 * 86_400), now: now))
    }
}

struct NotificationPlannerTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func item(_ minutes: Int) -> PlannedNotification {
        PlannedNotification(id: "n\(minutes)", fireDate: now.addingTimeInterval(Double(minutes) * 60), kind: .dose,
                            title: "t", body: "b", targetID: UUID())
    }

    @Test func keepsNearestSixtyFutureNotifications() {
        let all = (1...61).reversed().map(item)
        let selected = NotificationPlanner.select(all, now: now)
        #expect(selected.count == 60)
        #expect(selected.first?.id == "n1")
        #expect(selected.last?.id == "n60")
    }

    @Test func dropsPastNotifications() {
        let selected = NotificationPlanner.select([item(-5), item(0), item(5)], now: now)
        #expect(selected.map(\.id) == ["n5"])
    }
}
