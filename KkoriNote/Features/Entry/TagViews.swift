import CoreData
import KkoriPersistence
import SwiftUI

/// 기록 입력의 태그 선택 (FR-ENT-07).
struct TagPickerSection: View {
    @ObservedObject var pet: CDPet
    @Binding var selection: Set<NSManagedObjectID>
    @Binding var newTag: String

    var body: some View {
        let tags = (pet.tags ?? []).filter { $0.deletedAt == nil }.sorted { ($0.name ?? "") < ($1.name ?? "") }
        Section("태그") {
            if !tags.isEmpty {
                FlowLayout(spacing: Spacing.s) {
                    ForEach(tags) { tag in
                        let isOn = selection.contains(tag.objectID)
                        Button {
                            if isOn { selection.remove(tag.objectID) } else { selection.insert(tag.objectID) }
                        } label: {
                            Label(tag.name ?? "", systemImage: isOn ? "checkmark.circle.fill" : "number")
                                .font(.subheadline)
                                .padding(.horizontal, Spacing.m)
                                .frame(minHeight: minimumTapTarget)
                                .background(isOn ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            TextField("새 태그 (선택)", text: $newTag)
        }
    }
}

/// 반려동물별 태그 관리: 이름 변경·삭제(기록에서만 떨어짐).
struct TagManagerView: View {
    @ObservedObject var pet: CDPet
    @Environment(AppEnvironment.self) private var env
    @State private var renaming: CDTag?
    @State private var name = ""

    var body: some View {
        let tags = (pet.tags ?? []).filter { $0.deletedAt == nil }.sorted { ($0.name ?? "") < ($1.name ?? "") }
        List {
            ForEach(tags) { tag in
                HStack {
                    Label(tag.name ?? "", systemImage: "number")
                    Spacer()
                    Text("\((tag.entries ?? []).filter { $0.deletedAt == nil }.count)").foregroundStyle(.secondary)
                }
                .swipeActions {
                    if env.canWrite(tag) {
                        Button("삭제", role: .destructive) { try? env.tags.delete(tag) }
                        Button("이름 변경") {
                            name = tag.name ?? ""
                            renaming = tag
                        }
                    }
                }
            }
        }
        .overlay {
            if tags.isEmpty {
                EmptyStateView(title: "태그가 없어요", message: "기록을 입력할 때 태그를 붙이면 여기에서 관리할 수 있어요.")
            }
        }
        .navigationTitle("태그")
        .alert("태그 이름 변경", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("이름", text: $name)
            Button("저장") { if let renaming { try? env.tags.rename(renaming, to: name) } }
            Button("취소", role: .cancel) {}
        }
    }
}
