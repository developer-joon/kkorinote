import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 타임라인 맨 위 "다가오는 일정": 지금부터 7일 안의 병원 예약과 자유 일정 (1.1). 약은 홈 "오늘 할 일"에 둔다.
struct TimelineUpcomingSection: View {
    let petID: UUID?
    @FetchRequest private var appointments: FetchedResults<CDAppointment>
    @FetchRequest private var reminders: FetchedResults<CDReminder>

    init(petID: UUID?) {
        self.petID = petID
        _appointments = FetchRequest(fetchRequest: AppointmentRepository.scheduledRequest(petIDs: petID.map { [$0] }))
        _reminders = FetchRequest(fetchRequest: ReminderRepository.openRequest(petIDs: petID.map { [$0] }))
    }

    private enum Item: Identifiable {
        case appointment(CDAppointment, Date)
        case reminder(CDReminder, Date)

        var id: NSManagedObjectID {
            switch self {
            case .appointment(let a, _): a.objectID
            case .reminder(let r, _): r.objectID
            }
        }

        var date: Date {
            switch self {
            case .appointment(_, let d), .reminder(_, let d): d
            }
        }
    }

    private func items(now: Date) -> [Item] {
        let a = appointments.filter { $0.pet?.status == .active }.compactMap { appt -> Item? in
            appt.scheduledAt.flatMap { UpcomingWindow.contains($0, now: now) ? .appointment(appt, $0) : nil }
        }
        let r = reminders.filter { $0.pet?.status == .active }.compactMap { reminder -> Item? in
            reminder.fireAt.flatMap { UpcomingWindow.contains($0, now: now) ? .reminder(reminder, $0) : nil }
        }
        return (a + r).sorted { $0.date < $1.date }
    }

    var body: some View {
        let items = items(now: Date())
        if !items.isEmpty {
            Section("다가오는 일정") {
                ForEach(items) { item in
                    switch item {
                    case .appointment(let appointment, _):
                        NavigationLink(value: appointment) {
                            AppointmentRow(appointment: appointment, showsPet: petID == nil)
                        }
                    case .reminder(let reminder, _):
                        ReminderRow(reminder: reminder, showsPet: petID == nil)
                    }
                }
            }
        }
    }
}
