import KkoriDomain
import SwiftUI

/// 반복 규칙 편집 상태 (FR-MED-02).
struct ScheduleDraft: Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case daily, weekly, everyNDays, everyNHours, asNeeded
        var id: Self { self }
        var title: String {
            switch self {
            case .daily: String(localized: "매일")
            case .weekly: String(localized: "요일 지정")
            case .everyNDays: String(localized: "며칠마다")
            case .everyNHours: String(localized: "몇 시간마다")
            case .asNeeded: String(localized: "필요할 때")
            }
        }
    }

    var kind: Kind = .daily
    var times: [LocalTime] = [LocalTime(hour: 8, minute: 0)]
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    var dayInterval = 2
    var hourInterval = 8
    var startTime = LocalTime(hour: 8, minute: 0)
    /// 미리 알림(분). 0 = 정시 (FR-NTF-02).
    var reminderOffsets: Set<Int> = [0]

    init() {}

    init(rule: RecurrenceRule, offsets: [Int]) {
        reminderOffsets = Set(offsets)
        switch rule {
        case .daily(let times): kind = .daily; self.times = times.sorted()
        case .weekly(let days, let times): kind = .weekly; weekdays = days; self.times = times.sorted()
        case .everyNDays(let n, let times): kind = .everyNDays; dayInterval = n; self.times = times.sorted()
        case .everyNHours(let n, let start): kind = .everyNHours; hourInterval = n; startTime = start
        case .asNeeded: kind = .asNeeded
        }
    }

    var rule: RecurrenceRule? {
        let uniqueTimes = Array(Set(times)).sorted()
        switch kind {
        case .daily: return uniqueTimes.isEmpty ? nil : .daily(times: uniqueTimes)
        case .weekly: return uniqueTimes.isEmpty || weekdays.isEmpty ? nil : .weekly(weekdays: weekdays, times: uniqueTimes)
        case .everyNDays: return uniqueTimes.isEmpty ? nil : .everyNDays(interval: dayInterval, times: uniqueTimes)
        case .everyNHours: return .everyNHours(interval: hourInterval, start: startTime)
        case .asNeeded: return .asNeeded
        }
    }

    static let offsetChoices = [0, 10, 30, 60]
}

struct ScheduleBuilder: View {
    @Binding var draft: ScheduleDraft

    var body: some View {
        Section("복용 일정") {
            Picker("반복", selection: $draft.kind) {
                ForEach(ScheduleDraft.Kind.allCases) { Text($0.title).tag($0) }
            }
            switch draft.kind {
            case .daily:
                timesEditor
            case .weekly:
                weekdayPicker
                timesEditor
            case .everyNDays:
                Stepper(String(localized: "\(draft.dayInterval)일마다"), value: $draft.dayInterval, in: 2...90)
                timesEditor
            case .everyNHours:
                Stepper(String(localized: "\(draft.hourInterval)시간마다"), value: $draft.hourInterval, in: 1...72)
                DatePicker("첫 투약 시각", selection: binding(for: $draft.startTime), displayedComponents: .hourAndMinute)
            case .asNeeded:
                Text("필요할 때 기록하는 약은 알림이 없어요.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        if draft.kind != .asNeeded {
            Section("알림") {
                ForEach(ScheduleDraft.offsetChoices, id: \.self) { offset in
                    Toggle(offset == 0 ? String(localized: "정시") : String(localized: "\(NotificationService.offsetText(offset)) 전"),
                           isOn: Binding(
                            get: { draft.reminderOffsets.contains(offset) },
                            set: { if $0 { draft.reminderOffsets.insert(offset) } else { draft.reminderOffsets.remove(offset) } }))
                }
            }
        }
    }

    private var timesEditor: some View {
        Group {
            ForEach(draft.times.indices, id: \.self) { index in
                HStack {
                    DatePicker(String(localized: "\(index + 1)회차"), selection: binding(for: $draft.times[index]), displayedComponents: .hourAndMinute)
                    if draft.times.count > 1 {
                        Button(role: .destructive) { draft.times.remove(at: index) } label: {
                            Image(systemName: "minus.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("\(index + 1)회차 삭제")
                    }
                }
            }
            if draft.times.count < 12 {
                Button("시각 추가", systemImage: "plus") {
                    let last = draft.times.last ?? LocalTime(hour: 8, minute: 0)
                    draft.times.append(LocalTime(hour: (last.hour + 4) % 24, minute: last.minute))
                }
            }
        }
    }

    private var weekdayPicker: some View {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        return HStack {
            ForEach(1...7, id: \.self) { day in
                let isOn = draft.weekdays.contains(day)
                Button {
                    if isOn { draft.weekdays.remove(day) } else { draft.weekdays.insert(day) }
                } label: {
                    Text(symbols[day - 1])
                        .font(.subheadline.weight(isOn ? .bold : .regular))
                        .frame(maxWidth: .infinity, minHeight: minimumTapTarget)
                        .background(isOn ? Color.accentColor.opacity(0.2) : Color(.tertiarySystemFill), in: .circle)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    private func binding(for time: Binding<LocalTime>) -> Binding<Date> {
        Binding(get: { time.wrappedValue.asDate }, set: { time.wrappedValue = LocalTime(date: $0) })
    }
}
