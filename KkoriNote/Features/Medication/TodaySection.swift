import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 홈 "오늘 할 일" (FR-HOM-01): 오늘 투약을 시각순으로.
struct TodaySection: View {
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        DoseAgendaReader(petIDs: petID.map { [$0] }, interval: DoseAgenda.today()) { entries in
            if !entries.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    HStack {
                        Text("오늘 할 일").font(.title3.bold())
                        Spacer()
                        let done = entries.filter { $0.item.state == .done || $0.item.state == .skipped }.count
                        Text("\(done)/\(entries.count)").font(.subheadline).foregroundStyle(.secondary)
                            .accessibilityLabel("\(entries.count)개 중 \(done)개 완료")
                    }
                    if env.notifications.authorization == .denied {
                        NotificationsOffBanner()
                    }
                    VStack(spacing: 0) {
                        ForEach(entries) { entry in
                            DoseRow(entry: entry, showsPet: petID == nil)
                            if entry.id != entries.last?.id { Divider() }
                        }
                    }
                    .card()
                }
            }
        }
    }
}

/// 알림 권한이 거절됐을 때 인앱 대체 안내 (FR-NTF-06).
struct NotificationsOffBanner: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            Image(systemName: "bell.slash.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("알림이 꺼져 있어 투약 시간을 알려드릴 수 없어요.").font(.subheadline)
                Button("설정 열기") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .card()
    }
}
