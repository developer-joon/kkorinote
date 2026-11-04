import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 반려동물 관리 (S-61).
struct PetListView: View {
    @Environment(AppEnvironment.self) private var env
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>
    @State private var addingPet = false

    var body: some View {
        List {
            ForEach(pets) { pet in
                NavigationLink(value: pet) {
                    HStack(spacing: Spacing.m) {
                        PetAvatar(pet: pet)
                        VStack(alignment: .leading) {
                            Text(pet.displayName).font(.headline)
                            Text(subtitle(pet)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onMove { from, to in
                var ordered = Array(pets)
                ordered.move(fromOffsets: from, toOffset: to)
                try? env.pets.move(ordered)
            }
            Section {
                AdBanner(placement: .petList)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
        .overlay {
            if pets.isEmpty {
                EmptyStateView(title: "등록된 반려동물이 없어요", message: "반려동물을 추가해 기록을 시작하세요.", actionTitle: "반려동물 추가") { addingPet = true }
            }
        }
        .navigationTitle("반려동물")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("반려동물 추가", systemImage: "plus") { addingPet = true }
            }
            ToolbarItem(placement: .topBarLeading) { EditButton() }
        }
        .sheet(isPresented: $addingPet) { PetEditorView(pet: nil) }
    }

    private func subtitle(_ pet: CDPet) -> String {
        var parts = [pet.breed ?? pet.speciesOther ?? pet.species.title]
        if let birth = pet.birthLocalDate { parts.append(PetAge.text(birth: birth, estimated: pet.birthDateEstimated)) }
        if pet.status == .memorial { parts.append(String(localized: "추모")) }
        return parts.joined(separator: " · ")
    }
}
