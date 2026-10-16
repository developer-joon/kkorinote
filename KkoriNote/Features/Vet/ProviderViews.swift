import CoreData
import KkoriPersistence
import SwiftUI

/// 동물병원 목록 (S-50).
struct ProviderListView: View {
    let petID: UUID?
    @Environment(AppEnvironment.self) private var env
    @FetchRequest private var providers: FetchedResults<CDProvider>
    @State private var adding = false
    @State private var editing: CDProvider?

    init(petID: UUID?) {
        self.petID = petID
        _providers = FetchRequest(fetchRequest: ProviderRepository.providersRequest(petIDs: petID.map { [$0] }))
    }

    var body: some View {
        List {
            ForEach(providers) { provider in
                Button { editing = provider } label: {
                    VStack(alignment: .leading) {
                        Text(provider.name ?? "").font(.headline)
                        Text([provider.veterinarian, provider.phone, petID == nil ? provider.pet?.displayName : nil].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .swipeActions {
                    if env.canWrite(provider) {
                        Button("삭제", role: .destructive) { try? env.providers.softDelete(provider) }
                    }
                }
            }
        }
        .overlay {
            if providers.isEmpty {
                EmptyStateView(title: "등록된 병원이 없어요", message: "다니는 동물병원을 등록하면 예약과 리포트에 쓸 수 있어요.",
                               actionTitle: petID == nil ? nil : "병원 추가") { adding = true }
            }
        }
        .navigationTitle("동물병원")
        .toolbar {
            if petID != nil { Button("병원 추가", systemImage: "plus") { adding = true } }
        }
        .sheet(isPresented: $adding) { if let petID { ProviderEditorView(provider: nil, petID: petID) } }
        .sheet(item: $editing) { provider in
            if let petID = provider.pet?.id { ProviderEditorView(provider: provider, petID: petID) }
        }
    }
}

struct ProviderEditorView: View {
    let provider: CDProvider?
    let petID: UUID
    var onCreated: ((CDProvider) -> Void)?
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var phone = ""
    @State private var address = ""
    @State private var veterinarian = ""
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("병원 이름", text: $name)
                TextField("전화번호", text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber)
                TextField("주소", text: $address).textContentType(.fullStreetAddress)
                TextField("담당 수의사", text: $veterinarian)
                TextField("메모", text: $note, axis: .vertical)
                if let provider { ProviderContactSection(provider: provider) }
            }
            .navigationTitle(provider == nil ? "병원 추가" : "병원 정보")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save).disabled(name.nilIfBlank == nil || (provider.map { !env.canWrite($0) } ?? false))
                }
            }
            .onAppear {
                guard let provider else { return }
                name = provider.name ?? ""
                phone = provider.phone ?? ""
                address = provider.address ?? ""
                veterinarian = provider.veterinarian ?? ""
                note = provider.note ?? ""
            }
        }
    }

    private func save() {
        if let provider {
            provider.name = name.nilIfBlank
            provider.phone = phone.nilIfBlank
            provider.address = address.nilIfBlank
            provider.veterinarian = veterinarian.nilIfBlank
            provider.note = note.nilIfBlank
            try? env.providers.saveEdits(provider)
        } else if let created = try? env.providers.create(petID: petID, name: name, phone: phone.nilIfBlank, address: address.nilIfBlank,
                                                          veterinarian: veterinarian.nilIfBlank, note: note.nilIfBlank) {
            onCreated?(created)
        }
        dismiss()
    }
}

/// 전화 탭 → 통화, 주소 탭 → 지도 (FR-VET-05).
struct ProviderContactSection: View {
    @ObservedObject var provider: CDProvider

    var body: some View {
        Section(provider.name ?? "") {
            if let phone = provider.phone, let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") {
                Link(destination: url) { Label(phone, systemImage: "phone.fill") }
            }
            if let address = provider.address,
               let query = address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let url = URL(string: "maps://?q=\(query)") {
                Link(destination: url) { Label(address, systemImage: "map.fill") }
            }
        }
    }
}
