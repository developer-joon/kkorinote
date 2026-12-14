import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI
import UniformTypeIdentifiers

/// 기록 입력·수정 시트 (S-21).
struct EntryEditorView: View {
    enum Mode {
        case create(petID: UUID?, kind: EntryKind?)
        case edit(CDEntry)
    }

    let mode: Mode
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>

    /// 저장 버튼 연타·재시도 시 같은 값 → 1건만 저장 (FR-COM-01).
    @State private var clientRequestID = UUID()
    @State private var petID: UUID?
    @State private var kind: EntryKind?
    @State private var form = EntryForm()
    @State private var occurredAt = Date()
    @State private var note = ""
    @State private var errorMessage: String?
    @State private var didLoad = false
    @State private var selectedTags: Set<NSManagedObjectID> = []
    @State private var newTag = ""
    @State private var pendingPhotos: [PendingPhoto] = []
    @State private var loadingPhotos = 0
    @State private var photosFailed = false

    var body: some View {
        NavigationStack {
            Group {
                if let kind {
                    formView(kind)
                } else {
                    EntryKindPicker(kinds: availableKinds) { kind = $0 }
                }
            }
            .navigationTitle(kind?.title ?? String(localized: "기록 추가"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                if let kind {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("저장") { save(kind) }
                            .disabled(form.payload(for: kind) == nil || selectedPet == nil || loadingPhotos > 0)
                    }
                }
            }
            .alert("사진 일부를 붙이지 못했어요", isPresented: $photosFailed) {
                Button("확인") { dismiss() }
            } message: {
                Text("기록은 저장됐어요. 기록 상세에서 사진을 다시 추가해 주세요.")
            }
            .alert("저장하지 못했어요", isPresented: .constant(errorMessage != nil)) {
                Button("확인") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .onAppear(perform: load)
    }

    private var writablePets: [CDPet] {
        pets.filter { $0.status == .active && env.canWrite($0) }
    }

    private var selectedPet: CDPet? {
        if case .edit(let entry) = mode { return entry.pet }
        return writablePets.first { $0.id == petID }
    }

    private var availableKinds: [EntryKind] {
        EntryKind.allCases.filter { $0 != .dose && ($0 != .heat || selectedPet?.heatTrackingEnabled == true) }
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    @ViewBuilder
    private func formView(_ kind: EntryKind) -> some View {
        Form {
            if !isEditing, writablePets.count > 1 {
                Picker("반려동물", selection: $petID) {
                    ForEach(writablePets) { pet in
                        Text(pet.displayName).tag(Optional(pet.id))
                    }
                }
            }
            Section {
                DatePicker("시각", selection: $occurredAt)
            }
            EntryFields(kind: kind, form: $form)
            Section("메모") {
                TextField("메모 (선택)", text: $note, axis: .vertical)
                    .lineLimit(3...8)
            }
            switch mode {
            case .create:
                PendingPhotosSection(photos: $pendingPhotos, loadingCount: $loadingPhotos, keepOriginal: env.settings.keepOriginalPhotos)
            case .edit(let entry):
                AttachmentSection(entry: entry)
            }
            if let pet = selectedPet {
                TagPickerSection(pet: pet, selection: $selectedTags, newTag: $newTag)
            }
            if [.symptom, .weight, .measurement, .vaccination, .vetVisit].contains(kind) {
                Section { MedicalDisclaimer() }
            }
        }
        .keyboardDoneButton()
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        form = EntryForm(defaultWeightUnit: env.settings.weightUnit)
        switch mode {
        case .create(let petID, let kind):
            self.petID = petID ?? (writablePets.count == 1 ? writablePets.first?.id : env.settings.selectedPetID ?? writablePets.first?.id)
            self.kind = kind
        case .edit(let entry):
            petID = entry.pet?.id
            kind = entry.kind
            occurredAt = entry.occurredAt ?? Date()
            note = entry.note ?? ""
            selectedTags = Set((entry.tags ?? []).map(\.objectID))
            if let payload = entry.decodedPayload {
                form = EntryForm(payload: payload, defaultWeightUnit: env.settings.weightUnit)
            }
        }
    }

    private func save(_ kind: EntryKind) {
        guard let payload = form.payload(for: kind), let pet = selectedPet, let petID = pet.id else { return }
        do {
            let saved: CDEntry
            switch mode {
            case .create:
                saved = try env.entries.create(
                    EntryDraft(clientRequestID: clientRequestID, petID: petID, payload: payload, occurredAt: occurredAt, note: note),
                    author: env.settings.authorName)
                Analytics.trackEntryCreated()
            case .edit(let entry):
                try env.entries.update(entry, payload: payload, occurredAt: occurredAt, note: note, editor: env.settings.authorName)
                saved = entry
            }
            var tags = (pet.tags ?? []).filter { selectedTags.contains($0.objectID) && $0.deletedAt == nil }
            if let name = newTag.nilIfBlank { tags.insert(try env.tags.findOrCreate(name: name, petID: petID)) }
            if Set(tags) != (saved.tags ?? []) { try env.tags.setTags(Array(tags), on: saved) }
            // 기록이 저장된 뒤에만 사진을 붙인다. 사진이 실패해도 기록은 남긴다.
            var failed = false
            for photo in pendingPhotos {
                do {
                    try env.attachments.add(to: saved, data: photo.stored, thumbnail: photo.thumbnail, contentType: UTType.heic.identifier, documentType: .photo, title: nil)
                } catch {
                    failed = true
                }
            }
            pendingPhotos = []
            if failed { photosFailed = true } else { dismiss() }
        } catch PersistenceError.readOnly {
            errorMessage = String(localized: "보기만 가능하도록 공유된 반려동물이에요.")
        } catch {
            errorMessage = String(localized: "잠시 후 다시 시도해 주세요.")
        }
    }
}

struct EntryKindPicker: View {
    let kinds: [EntryKind]
    let onSelect: (EntryKind) -> Void

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Spacing.m)], spacing: Spacing.m) {
                ForEach(kinds, id: \.self) { kind in
                    Button { onSelect(kind) } label: {
                        VStack(spacing: Spacing.s) {
                            Image(systemName: kind.symbolName).font(.title2)
                            Text(kind.title).font(.subheadline).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 88)
                        .background(Color.cardBackground, in: .rect(cornerRadius: Radius.card))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Spacing.l)
        }
        .background(Color.screenBackground)
    }
}
