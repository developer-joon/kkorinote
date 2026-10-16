import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 병원·일정 (S-46): 월 달력 + 선택한 날의 예약·일정 목록, 다가오는 일정 목록.
struct ScheduleCalendarView: View {
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env
    @FetchRequest private var appointments: FetchedResults<CDAppointment>
    @FetchRequest private var reminders: FetchedResults<CDReminder>
    @State private var selectedDate = Date()
    @State private var mode = Mode.list
    @State private var addingAppointment = false
    @State private var addingReminder = false

    enum Mode: Hashable { case calendar, list }

    init(petID: UUID?) {
        self.petID = petID
        _appointments = FetchRequest(fetchRequest: AppointmentRepository.scheduledRequest(petIDs: petID.map { [$0] }))
        _reminders = FetchRequest(fetchRequest: ReminderRepository.openRequest(petIDs: petID.map { [$0] }))
    }

    var body: some View {
        List {
            Picker("보기", selection: $mode) {
                Text("목록").tag(Mode.list)
                Text("달력").tag(Mode.calendar)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)

            if mode == .calendar {
                DatePicker("날짜", selection: $selectedDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                let day = items.filter { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
                Section(selectedDate.formatted(date: .complete, time: .omitted)) {
                    if day.isEmpty {
                        Text("이 날은 일정이 없어요").foregroundStyle(.secondary)
                    }
                    ForEach(day) { row($0) }
                }
            } else {
                let grouped = Dictionary(grouping: items) { Calendar.current.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
                ForEach(grouped.keys.sorted(), id: \.self) { month in
                    Section(month.formatted(.dateTime.year().month(.wide))) {
                        ForEach(grouped[month] ?? []) { row($0) }
                    }
                }
            }
        }
        .overlay {
            if items.isEmpty && mode == .list {
                EmptyStateView(title: "예정된 일정이 없어요", message: "병원 예약이나 미용, 구충 같은 일정을 추가하면 미리 알려드려요.")
            }
        }
        .navigationTitle("병원·일정")
        .toolbar {
            Menu("추가", systemImage: "plus") {
                Button("병원 예약", systemImage: "cross.case") { addingAppointment = true }
                Button("자유 일정", systemImage: "bell") { addingReminder = true }
            }
        }
        .sheet(isPresented: $addingAppointment) { AppointmentEditorView(appointment: nil, initialPetID: petID) }
        .sheet(isPresented: $addingReminder) { ReminderEditorView(initialPetID: petID) }
        .navigationDestination(for: CDAppointment.self) { AppointmentDetailView(appointment: $0) }
    }

    struct Item: Identifiable {
        enum Source { case appointment(CDAppointment), reminder(CDReminder) }
        let id: NSManagedObjectID
        let date: Date
        let source: Source
    }

    private var items: [Item] {
        let a = appointments.filter { $0.pet?.status == .active }.compactMap { appt -> Item? in
            appt.scheduledAt.map { Item(id: appt.objectID, date: $0, source: .appointment(appt)) }
        }
        let r = reminders.filter { $0.pet?.status == .active }.compactMap { reminder -> Item? in
            reminder.fireAt.map { Item(id: reminder.objectID, date: $0, source: .reminder(reminder)) }
        }
        return (a + r).sorted { $0.date < $1.date }
    }

    @ViewBuilder
    private func row(_ item: Item) -> some View {
        switch item.source {
        case .appointment(let appointment):
            NavigationLink(value: appointment) {
                AppointmentRow(appointment: appointment, showsPet: petID == nil)
            }
        case .reminder(let reminder):
            ReminderRow(reminder: reminder, showsPet: petID == nil)
        }
    }
}

struct AppointmentRow: View {
    @ObservedObject var appointment: CDAppointment
    var showsPet: Bool

    var body: some View {
        HStack {
            Image(systemName: "cross.case.fill").foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let at = appointment.scheduledAt { DueStatusLabel(dueDate: at) }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        let what = appointment.title ?? appointment.type.title
        return showsPet ? "\(appointment.pet?.displayName ?? "") · \(what)" : what
    }

    private var subtitle: String {
        [appointment.scheduledAt?.formatted(date: .abbreviated, time: .shortened), appointment.provider?.name]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

struct ReminderRow: View {
    @ObservedObject var reminder: CDReminder
    var showsPet: Bool
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        HStack {
            Button {
                try? env.reminders.complete(reminder)
            } label: {
                Image(systemName: "circle").font(.title3).frame(width: minimumTapTarget, height: minimumTapTarget)
            }
            .buttonStyle(.borderless)
            .disabled(!env.canWrite(reminder))
            .accessibilityLabel("완료")
            VStack(alignment: .leading, spacing: 2) {
                Text(showsPet ? "\(reminder.pet?.displayName ?? "") · \(reminder.title ?? "")" : reminder.title ?? "")
                    .font(.subheadline.weight(.semibold))
                HStack(spacing: Spacing.xs) {
                    Text(reminder.fireAt ?? Date(), format: .dateTime.month().day().hour().minute())
                    if reminder.repeatRule != .none { Text("· \(reminder.repeatRule.title)") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .swipeActions {
            if env.canWrite(reminder) {
                Button("삭제", role: .destructive) { try? env.reminders.softDelete(reminder) }
            }
        }
    }
}

extension ReminderRepeat {
    var title: String {
        switch self {
        case .none: String(localized: "반복 안 함")
        case .daily: String(localized: "매일")
        case .weekly: String(localized: "매주")
        case .monthly: String(localized: "매월")
        }
    }
}
