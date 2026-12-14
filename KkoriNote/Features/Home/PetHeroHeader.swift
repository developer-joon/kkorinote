import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

/// 홈 상단 큰 사진 헤더 (1.1 다이어리 디자인): 반려동물 사진 위에 이름·나이·오늘 요약 카드를 겹쳐 둔다.
struct PetHeroHeader: View {
    @ObservedObject var pet: CDPet
    var onAddPet: () -> Void
    @FetchRequest private var todayEntries: FetchedResults<CDEntry>

    static let photoHeight: CGFloat = 250
    static let cardOverlap: CGFloat = 36
    /// 사진 없을 때 배경: 라이트는 크림, 다크는 어두운 갈색(아이콘 파스텔과 대비 확보).
    static let placeholderBackground = Color(UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(hex: 0x3A2E28) : UIColor(hex: 0xF3E4D8)
    })

    init(pet: CDPet, onAddPet: @escaping () -> Void) {
        self.pet = pet
        self.onAddPet = onAddPet
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
        _todayEntries = FetchRequest(fetchRequest: EntryRepository.timelineRequest(
            petIDs: pet.id.map { [$0] } ?? [], range: DateInterval(start: start, end: end)))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // 넓은 사진이 화면보다 넓게 레이아웃되지 않도록 고정 크기 판 위에 겹친다.
            Color.clear
                .frame(height: Self.photoHeight)
                .frame(maxWidth: .infinity)
                .overlay { photo }
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32))
            infoCard
                .padding(.horizontal, Spacing.l)
                .offset(y: Self.cardOverlap)
        }
        .padding(.bottom, Self.cardOverlap)
    }

    @ViewBuilder private var photo: some View {
        if let data = pet.photo, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
                .accessibilityLabel(Text("\(pet.displayName) 사진"))
        } else {
            // 사진이 없으면 빈 판 대신 크림 배경에 종류 아이콘.
            Image(systemName: pet.species.symbolName)
                .font(.system(size: 64))
                .foregroundStyle(.tint)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Self.placeholderBackground)
                .accessibilityHidden(true)
        }
    }

    private var infoCard: some View {
        HStack(alignment: .center, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pet.displayName).font(.title2.bold())
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                if pet.status == .memorial {
                    Label(pet.memorialText, systemImage: "sparkles").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text(todaySummary).font(.subheadline)
                }
                if pet.status != .memorial, let days = HomeSummary.daysTogether(adoption: pet.adoptionDate.flatMap(LocalDate.init(isoString:)), today: LocalDate(Date(), in: .current)) {
                    Text("함께한 지 \(days)일째").font(.caption.weight(.semibold)).foregroundStyle(.tint)
                }
            }
            Spacer(minLength: 0)
            Button(action: onAddPet) {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: minimumTapTarget, height: minimumTapTarget)
                    .overlay(Circle().strokeBorder(Color.accentColor.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
            }
            .accessibilityLabel("반려동물 추가")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .background(Color.cardBackground, in: .rect(cornerRadius: 22))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
    }

    private var subtitle: String {
        var parts = [pet.breed ?? pet.speciesOther ?? pet.species.title]
        if let birth = pet.birthLocalDate { parts.append(PetAge.text(birth: birth, estimated: pet.birthDateEstimated)) }
        return parts.joined(separator: " · ")
    }

    private var todaySummary: String {
        let counts = HomeSummary.todayCounts(todayEntries.compactMap(\.kind))
        guard !counts.isEmpty else { return String(localized: "오늘 기록이 아직 없어요") }
        return counts.map { "\($0.kind.title) \($0.count)" }.joined(separator: " · ")
    }
}
