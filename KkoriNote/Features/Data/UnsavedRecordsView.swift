import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 저장되지 않은 기록 보관함 (FR-SYN-03). 공유 권한이 바뀌어 iCloud에 올라가지 못한 기록의 사본을 보여주고 내보낸다.
struct UnsavedRecordsView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var records: [UnsavedRecord] = []
    @State private var exportURL: URL?
    @State private var confirmClear = false

    var body: some View {
        List {
            Section {
                ForEach(records.sorted { $0.occurredAt > $1.occurredAt }) { record in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("\(record.petName) · \(EntryKind(rawValue: record.kind)?.title ?? record.kind)").font(.subheadline.weight(.semibold))
                        if let summary = record.payload?.summary(weightUnit: env.settings.weightUnit), !summary.isEmpty {
                            Text(summary)
                        }
                        if let note = record.note { Text(note).font(.callout).foregroundStyle(.secondary) }
                        Text(record.occurredAt, format: .dateTime.year().month().day().hour().minute())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("공유 권한이 바뀌어 iCloud에 저장되지 못한 기록이에요. 이 기기에만 남아 있으니 필요하면 내보내 보관해 주세요.")
            }
            Section {
                if let exportURL {
                    ShareLink(item: exportURL) { Label("내보낸 파일 공유·저장", systemImage: "square.and.arrow.up") }
                } else {
                    Button("내보내기 (JSON)", systemImage: "square.and.arrow.up") { export() }
                }
                Button("보관함 비우기", role: .destructive) { confirmClear = true }
            }
        }
        .navigationTitle("저장되지 않은 기록")
        .onAppear { records = env.unsavedRecords.load() }
        .onDisappear { if let exportURL { try? FileManager.default.removeItem(at: exportURL.deletingLastPathComponent()) } }
        .confirmationDialog("보관함을 비울까요?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("비우기", role: .destructive) {
                try? env.clearUnsavedRecords()
                dismiss()
            }
        } message: {
            Text("비우면 이 기록들은 되돌릴 수 없어요. 먼저 내보내 두는 것을 권해요.")
        }
    }

    private func export() {
        guard let data = try? env.unsavedRecords.exportJSON() else { return }
        exportURL = TemporaryFiles.write(data, name: "unsaved-records.json")
    }
}
