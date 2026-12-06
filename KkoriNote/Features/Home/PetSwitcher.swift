import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 홈·타임라인·건강 상단 공통 반려동물 선택기. 선택은 탭 간에 공유되고 재실행해도 유지된다.
struct PetSwitcher: View {
    @Environment(AppEnvironment.self) private var env
    @FetchRequest(fetchRequest: PetRepository.visiblePetsRequest()) private var pets: FetchedResults<CDPet>
    @State private var addingPet = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.m) {
                if pets.count > 1 {
                    chip(title: String(localized: "전체"), isSelected: env.settings.selectedPetID == nil) {
                        Image(systemName: "pawprint.fill")
                            .frame(width: 40, height: 40)
                            .background(Color(.tertiarySystemFill), in: .circle)
                    } action: {
                        env.settings.selectedPetID = nil
                    }
                }
                ForEach(pets) { pet in
                    chip(title: pet.displayName, isSelected: env.settings.selectedPetID == pet.id) {
                        PetAvatar(pet: pet, size: 40).opacity(pet.status == .memorial ? 0.6 : 1)
                    } action: {
                        env.settings.selectedPetID = pet.id
                    }
                }
                Button { addingPet = true } label: {
                    Image(systemName: "plus")
                        .frame(width: 40, height: 40)
                        .background(Color(.tertiarySystemFill), in: .circle)
                }
                .accessibilityLabel("반려동물 추가")
                .frame(minWidth: minimumTapTarget, minHeight: minimumTapTarget)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.xs) // 선택 테두리(-3pt)가 스크롤 경계에 잘리지 않게
        }
        .sheet(isPresented: $addingPet) { PetEditorView(pet: nil) }
        .onAppear(perform: fixSelection)
        .onChange(of: pets.count) { fixSelection() }
    }

    /// 선택된 반려동물이 삭제됐거나, 1마리뿐이면 선택을 바로잡는다.
    private func fixSelection() {
        if let id = env.settings.selectedPetID, !pets.contains(where: { $0.id == id }) {
            env.settings.selectedPetID = nil
        }
        if env.settings.selectedPetID == nil, pets.count == 1 {
            env.settings.selectedPetID = pets.first?.id
        }
    }

    private func chip<Icon: View>(title: String, isSelected: Bool, @ViewBuilder icon: () -> Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                icon()
                    .overlay(Circle().strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2.5).padding(-3))
                Text(title)
                    .font(.caption.weight(isSelected ? .bold : .regular))
                    .lineLimit(1)
                    .frame(maxWidth: 64)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
