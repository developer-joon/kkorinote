import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 투약 한 건: 체크 버튼 1탭으로 완료 (FR-MED-04/05/07). 상태는 아이콘 + 텍스트 + 색으로 표시.
struct DoseRow: View {
    let entry: DoseAgenda.Entry
    var showsPet = true
    @Environment(AppEnvironment.self) private var env
    @State private var confirmSkip = false

    var body: some View {
        HStack(spacing: Spacing.m) {
            Button(action: toggle) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(color)
                    .frame(width: minimumTapTarget, height: minimumTapTarget)
            }
            .buttonStyle(.plain)
            .disabled(!canWrite)
            .accessibilityLabel(entry.item.state == .done ? "투약 완료 취소" : "투약 완료")

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    if showsPet { Text(entry.pet?.displayName ?? "").font(.caption).foregroundStyle(.secondary) }
                    Text(entry.medication.name ?? "").font(.subheadline.weight(.semibold))
                }
                Text("\(entry.item.scheduledAt.formatted(date: .omitted, time: .shortened)) · \(entry.medication.doseDescription)")
                    .font(.caption).foregroundStyle(.secondary)
                if let home = homeTimeText {
                    Text(home).font(.caption2).foregroundStyle(.secondary)
                }
                if let detail = detailText {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            statusLabel
        }
        .contextMenu {
            if canWrite, entry.item.state == .pending || entry.item.state == .late {
                Button("건너뜀", systemImage: "forward.fill") { confirmSkip = true }
            }
        }
        .confirmationDialog("이번 투약을 건너뛸까요?", isPresented: $confirmSkip, titleVisibility: .visible) {
            Button("건너뜀") { skip() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "건너뜀") { if canWrite { skip() } }
    }

    private var canWrite: Bool { env.canWrite(entry.medication) }

    private var icon: String {
        switch entry.item.state {
        case .done: "checkmark.circle.fill"
        case .skipped: "forward.circle.fill"
        case .late: "exclamationmark.circle"
        case .pending: "circle"
        }
    }

    private var color: Color {
        switch entry.item.state {
        case .done: .green
        case .skipped: .secondary
        case .late: .orange
        case .pending: .accentColor
        }
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch entry.item.state {
        case .done: StatusLabel(text: "완료", systemImage: "checkmark", tone: .success)
        case .skipped: StatusLabel(text: "건너뜀", systemImage: "forward.fill", tone: .neutral)
        case .late: StatusLabel(text: "지연", systemImage: "clock.badge.exclamationmark", tone: .warning)
        case .pending: EmptyView()
        }
    }

    /// 기기 시간대가 반려동물 거주 시간대와 다르면 거주지 시각을 함께 보여준다 (FR-MED-03, ADR-0006).
    private var homeTimeText: String? {
        guard let home = entry.pet?.homeTimeZone, home.secondsFromGMT(for: entry.item.scheduledAt) != TimeZone.current.secondsFromGMT(for: entry.item.scheduledAt) else { return nil }
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = home
        let city = home.identifier.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? home.identifier
        return String(localized: "\(city) 기준 \(entry.item.scheduledAt.formatted(style))")
    }

    private var detailText: String? {
        guard let event = entry.event, let at = event.completedAt else { return nil }
        let time = at.formatted(date: .omitted, time: .shortened)
        if let who = event.completedBy { return String(localized: "\(who)님 \(time)") }
        return time
    }

    private func toggle() {
        if let event = entry.event, entry.item.state == .done || entry.item.state == .skipped {
            try? env.doses.undo(event)
            return
        }
        guard let result = try? env.doses.complete(
            medication: entry.medication, scheduleID: entry.item.scheduleID, scheduledAt: entry.item.scheduledAt,
            at: Date(), by: env.settings.authorName) else { return }
        if !result.alreadyCompleted { Analytics.track(.doseCompleted) }
        if result.alreadyCompleted {
            let who = result.alreadyCompletedBy ?? String(localized: "다른 사람")
            let time = result.event.completedAt?.formatted(date: .omitted, time: .shortened) ?? ""
            env.toasts.show(Toast(message: String(localized: "이미 \(who)님이 \(time)에 완료했어요")))
        }
    }

    private func skip() {
        _ = try? env.doses.skip(medication: entry.medication, scheduleID: entry.item.scheduleID,
                                scheduledAt: entry.item.scheduledAt, at: Date(), by: env.settings.authorName, reason: nil)
    }
}

/// 투약 목록은 Core Data 변경 시 다시 계산해야 하므로 저장 알림을 구독한다.
struct DoseAgendaReader<Content: View>: View {
    let petIDs: [UUID]?
    let interval: DateInterval
    @ViewBuilder let content: ([DoseAgenda.Entry]) -> Content
    @Environment(AppEnvironment.self) private var env
    @State private var entries: [DoseAgenda.Entry] = []
    @State private var now = Date()

    var body: some View {
        content(entries)
            .onAppear(perform: reload)
            .onChange(of: petIDs) { reload() }
            .onReceive(NotificationCenter.default.publisher(for: .NSManagedObjectContextObjectsDidChange, object: env.context)) { _ in reload() }
            .task {
                // 지연 상태(+30분)가 시간이 지나면 바뀌도록 1분마다 갱신.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    reload()
                }
            }
    }

    private func reload() {
        now = Date()
        entries = (try? DoseAgenda(context: env.context).entries(petIDs: petIDs, in: interval, now: now)) ?? []
    }
}
