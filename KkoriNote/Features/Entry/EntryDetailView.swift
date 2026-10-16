import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 기록 상세 (S-22): 모든 필드, 작성자, 변경 이력.
struct EntryDetailView: View {
    @ObservedObject var entry: CDEntry
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                HStack(spacing: Spacing.m) {
                    Image(systemName: entry.kind?.symbolName ?? "note.text")
                        .font(.title2).foregroundStyle(.tint).frame(width: minimumTapTarget)
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(entry.kind?.title ?? "").font(.headline)
                        Text(entry.decodedPayload?.summary(weightUnit: env.settings.weightUnit) ?? "")
                            .font(.body)
                    }
                }
                LabeledContent("반려동물", value: entry.pet?.displayName ?? "")
                LabeledContent("시각") {
                    Text(entry.occurredAt ?? Date(), format: .dateTime.year().month().day().hour().minute())
                }
                if let note = entry.note {
                    Text(note)
                }
                let tagNames = (entry.tags ?? []).compactMap(\.name).sorted()
                if !tagNames.isEmpty {
                    LabeledContent("태그", value: tagNames.map { "#\($0)" }.joined(separator: " "))
                }
            }
            if case .vaccination(let v) = entry.decodedPayload, let due = v.nextDue {
                Section {
                    LabeledContent("다음 예정일") { Text(due.startOfDay(in: .current), format: .dateTime.year().month().day()) }
                    if let lot = v.lotNumber { LabeledContent("로트 번호", value: lot) }
                }
            }
            if case .vetVisit(let v) = entry.decodedPayload, let cost = v.cost {
                Section {
                    LabeledContent("비용") { Text(cost, format: .currency(code: v.currencyCode)) }
                }
            }
            AttachmentSection(entry: entry)
            Section("기록 정보") {
                if let author = entry.authorName { LabeledContent("작성", value: author) }
                LabeledContent("작성 시각") { Text(entry.createdAt ?? Date(), format: .dateTime) }
                if entry.revision > 0 {
                    LabeledContent("마지막 수정") { Text(entry.updatedAt ?? Date(), format: .dateTime) }
                }
            }
            let log = entry.decodedChangeLog
            if !log.isEmpty {
                Section("변경 이력") {
                    ForEach(Array(log.reversed().enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(item.at, format: .dateTime)
                            Text(changeDescription(item)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if entry.kind.map({ [.symptom, .weight, .measurement, .vaccination, .vetVisit].contains($0) }) == true {
                Section { MedicalDisclaimer() }
            }
        }
        .navigationTitle(entry.kind?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if env.canWrite(entry) {
                if entry.kind != .dose {
                    ToolbarItem(placement: .primaryAction) {
                        Button("수정") { isEditing = true }
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button("삭제", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            EntryEditorView(mode: .edit(entry))
        }
        .confirmationDialog("이 기록을 삭제할까요?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(entry.kind == .dose ? "투약 기록 취소" : "휴지통으로 이동", role: .destructive) {
                if entry.kind == .dose {
                    try? env.doses.undo(mirror: entry)
                } else {
                    try? env.entries.softDelete(entry)
                }
                dismiss()
            }
        } message: {
            Text(entry.kind == .dose ? "투약하지 않은 상태로 돌아가요." : "휴지통에서 30일 동안 복구할 수 있어요.")
        }
    }

    private func changeDescription(_ item: ChangeLogItem) -> String {
        let fields = item.fields.map { field -> String in
            switch field {
            case "payload": String(localized: "내용")
            case "occurredAt": String(localized: "시각")
            case "note": String(localized: "메모")
            default: field
            }
        }.joined(separator: ", ")
        if let by = item.by {
            return String(localized: "\(by)님이 \(fields) 수정")
        }
        return String(localized: "\(fields) 수정")
    }
}
