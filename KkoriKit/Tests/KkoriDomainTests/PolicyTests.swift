import Foundation
import Testing
@testable import KkoriDomain

struct FreeTierPolicyTests {
    @Test func freeUserCanAddOnlyFirstActivePet() {
        #expect(FreeTierPolicy.canAddPet(activePets: 0, entitlement: .free))
        #expect(!FreeTierPolicy.canAddPet(activePets: 1, entitlement: .free))
        #expect(FreeTierPolicy.canAddPet(activePets: 12, entitlement: .pro))
    }

    @Test func memorialPetsDoNotCountTowardLimit() {
        let pets = [PetStatus.active, .memorial, .memorial]
        #expect(FreeTierPolicy.activeCount(pets) == 1)
        #expect(FreeTierPolicy.canAddPet(activePets: FreeTierPolicy.activeCount([.memorial]), entitlement: .free))
    }

    @Test func attachmentLimitOnlyBlocksNewOnes() {
        #expect(FreeTierPolicy.canAddAttachment(existing: 29, entitlement: .free))
        #expect(!FreeTierPolicy.canAddAttachment(existing: 30, entitlement: .free))
        #expect(FreeTierPolicy.canAddAttachment(existing: 500, entitlement: .pro))
    }

    @Test func chartWindowStartForFreeIsNinetyDaysBack() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(FreeTierPolicy.chartWindowStart(now: now, entitlement: .free) == now.addingTimeInterval(-90 * 86_400))
        #expect(FreeTierPolicy.chartWindowStart(now: now, entitlement: .pro) == nil)
    }
}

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
