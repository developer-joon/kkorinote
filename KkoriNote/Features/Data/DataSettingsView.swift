import CoreData
import KkoriPersistence
import SwiftUI

/// 데이터 권리 (S-94/95): 전체 내보내기(무료), 모든 데이터 삭제(7일 유예).
struct DataSettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var exporting = false
    @State private var exportURL: URL?
    @State private var exportError = false
    @State private var showingDelete = false

    var body: some View {
        List {
            Section {
                if let exportURL {
                    ShareLink(item: exportURL) { Label("내보낸 파일 공유·저장", systemImage: "square.and.arrow.up") }
                } else {
                    Button {
                        Task { await export() }
                    } label: {
                        HStack {
                            Label("전체 데이터 내보내기", systemImage: "archivebox")
                            if exporting { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(exporting)
                }
            } footer: {
                Text("모든 반려동물·기록·약·첨부를 JSON, CSV, 원본 파일로 묶어 zip으로 만들어요. 공유 화면을 닫으면 이 기기의 임시 파일은 지워져요.")
            }
            Section {
                NavigationLink("휴지통") { TrashView() }
                if env.unsavedRecordCount > 0 {
                    NavigationLink {
                        UnsavedRecordsView()
                    } label: {
                        LabeledContent("저장되지 않은 기록", value: "\(env.unsavedRecordCount)")
                    }
                }
            }
            Section {
                if let due = env.deletionDueDate {
                    LabeledContent("삭제 예정", value: due.formatted(date: .long, time: .shortened))
                    Button("삭제 취소") { try? env.cancelDeletion() }
                } else {
                    Button("모든 데이터 삭제", role: .destructive) { showingDelete = true }
                }
            } footer: {
                Text("이 기기와 내 iCloud의 꼬리노트 데이터, 내가 공유한 반려동물, AI 사용 기록이 삭제돼요. 요청 후 7일 동안 취소할 수 있어요.")
            }
        }
        .navigationTitle("데이터")
        .alert("내보내지 못했어요", isPresented: $exportError) { Button("확인") {} } message: {
            Text("저장공간을 확인한 뒤 다시 시도해 주세요.")
        }
        .sheet(isPresented: $showingDelete) { DeleteAllDataSheet() }
        .onDisappear { if let exportURL { try? FileManager.default.removeItem(at: exportURL.deletingLastPathComponent()) } }
    }

    private func export() async {
        exporting = true
        defer { exporting = false }
        await Task.yield()
        do {
            exportURL = try DataExportService.export(context: env.context, weightUnit: env.settings.weightUnit)
            Analytics.track(.fullExport)
        } catch {
            exportError = true
        }
    }
}

/// 전체 삭제 확인 (UF-08): 영향 범위 → 내보내기 권유 → "삭제" 입력 → 7일 유예 시작.
struct DeleteAllDataSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>
    @State private var confirmation = ""

    private var confirmWord: String { String(localized: "삭제") }

    var body: some View {
        NavigationStack {
            Form {
                Section("삭제되는 항목") {
                    let impacts = pets.map { env.pets.impact(of: $0) }
                    LabeledContent("반려동물", value: "\(pets.count)")
                    LabeledContent("기록", value: "\(impacts.reduce(0) { $0 + $1.entries })")
                    LabeledContent("약", value: "\(impacts.reduce(0) { $0 + $1.medications })")
                    LabeledContent("첨부", value: "\(impacts.reduce(0) { $0 + $1.attachments })")
                }
                Section {
                    Text("먼저 '전체 데이터 내보내기'로 사본을 저장해 두는 것을 권해요.")
                    Text("요청하면 7일 동안 앱이 읽기 전용이 되고, 그 사이 언제든 취소할 수 있어요. 7일이 지나면 되돌릴 수 없어요.")
                        .foregroundStyle(.secondary)
                }
                Section("확인을 위해 '\(confirmWord)'를 입력해 주세요") {
                    TextField(confirmWord, text: $confirmation)
                }
                Section {
                    Button("7일 뒤 모든 데이터 삭제", role: .destructive) {
                        try? env.requestDeletion()
                        Analytics.track(.deletionRequested)
                        dismiss()
                    }
                    .disabled(confirmation.trimmingCharacters(in: .whitespaces) != confirmWord)
                }
            }
            .navigationTitle("모든 데이터 삭제")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } } }
        }
    }
}

/// 유예 중 모든 화면 상단 배너.
struct DeletionPendingBanner: View {
    let due: Date
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        HStack {
            Label("\(due.formatted(date: .abbreviated, time: .shortened))에 모든 데이터가 삭제돼요", systemImage: "trash")
                .font(.footnote)
            Spacer()
            Button("취소") { try? env.cancelDeletion() }.font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(.red.opacity(0.15))
    }
}
