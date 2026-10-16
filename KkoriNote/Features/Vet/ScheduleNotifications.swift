import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence

/// 병원 예약·자유 일정 알림 계획 (FR-NTF-01/02). 기본 미리 알림: 예약 1시간·1일 전.
enum ScheduleNotifications {
    static func plan(env: AppEnvironment, now: Date) throws -> [PlannedNotification] {
        var plan: [PlannedNotification] = []
        for appointment in try env.context.fetch(AppointmentRepository.scheduledRequest(petIDs: nil)) {
            guard appointment.pet?.status == .active, let id = appointment.id, let at = appointment.scheduledAt else { continue }
            let petName = appointment.pet?.displayName ?? ""
            let what = appointment.title ?? appointment.type.title
            for offset in appointment.reminderOffsetMinutes {
                let fireDate = at.addingTimeInterval(-Double(offset) * 60)
                guard fireDate > now else { continue }
                plan.append(PlannedNotification(
                    id: "appt.\(id.uuidString).\(offset)", fireDate: fireDate, kind: .appointment,
                    title: offset == 0 ? String(localized: "\(petName) \(what) 시간이에요")
                        : String(localized: "\(petName) \(what) \(NotificationService.offsetText(offset)) 전이에요"),
                    body: [appointment.provider?.name, at.formatted(date: .abbreviated, time: .shortened)].compactMap { $0 }.joined(separator: " · "),
                    targetID: id,
                    userInfo: [NotificationService.InfoKey.route: "appointment", NotificationService.InfoKey.eventID: id.uuidString]))
            }
        }
        for reminder in try env.context.fetch(ReminderRepository.openRequest(petIDs: nil)) {
            guard reminder.pet?.status == .active, let id = reminder.id, let at = reminder.fireAt else { continue }
            for offset in reminder.reminderOffsetMinutes {
                let fireDate = at.addingTimeInterval(-Double(offset) * 60)
                guard fireDate > now else { continue }
                plan.append(PlannedNotification(
                    id: "rem.\(id.uuidString).\(offset)", fireDate: fireDate, kind: .reminder,
                    title: "\(reminder.pet?.displayName ?? "") · \(reminder.title ?? "")",
                    body: offset == 0 ? String(localized: "일정 시간이에요") : String(localized: "\(NotificationService.offsetText(offset)) 전이에요"),
                    targetID: id))
            }
        }
        return plan
    }
}
