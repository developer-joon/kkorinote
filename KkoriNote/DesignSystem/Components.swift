import CoreData
import KkoriDomain
import KkoriPersistence
import SwiftUI

struct PetAvatar: View {
    let photo: Data?
    let species: Species
    var size: CGFloat = 44

    init(pet: CDPet?, size: CGFloat = 44) {
        photo = pet?.photo
        species = pet?.species ?? .other
        self.size = size
    }

    var body: some View {
        Group {
            if let photo, let image = UIImage(data: photo) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: species.symbolName)
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(.tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.accentColor.opacity(0.15))
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

struct EmptyStateView: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: Spacing.m) {
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, Spacing.s)
            }
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity)
    }
}

/// 상태는 색만으로 구분하지 않는다: 아이콘 + 텍스트 + 색 (NFR-06).
struct StatusLabel: View {
    enum Tone { case neutral, success, warning, danger }

    let text: LocalizedStringKey
    let systemImage: String
    var tone: Tone = .neutral

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, Spacing.xs)
            .background(color.opacity(0.12), in: .capsule)
    }

    private var color: Color {
        switch tone {
        case .neutral: .secondary
        case .success: .green
        case .warning: .orange
        case .danger: .red
        }
    }
}

/// 건강 관련 화면 하단 고정 고지 (FEATURE_SPEC §0.4).
struct MedicalDisclaimer: View {
    var body: some View {
        Text("꼬리노트는 기록 도구이며 진단이나 치료를 대신하지 않습니다. 반려동물의 건강은 수의사와 상담하세요.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct OfflineBanner: View {
    var body: some View {
        Label("오프라인 · 기록은 이 기기에 저장되고 연결되면 동기화됩니다", systemImage: "wifi.slash")
            .font(.footnote)
            .padding(.vertical, Spacing.s)
            .padding(.horizontal, Spacing.l)
            .frame(maxWidth: .infinity)
            .background(.thinMaterial)
    }
}

/// 공유받은 읽기 전용 반려동물 화면 상단 표시 (FEATURE_SPEC §0.1).
struct ReadOnlyBanner: View {
    var body: some View {
        Label("보기만 가능하도록 공유된 반려동물이에요", systemImage: "eye")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

extension Species {
    var symbolName: String {
        switch self {
        case .dog: "dog.fill"
        case .cat: "cat.fill"
        case .rabbit: "rabbit.fill"
        case .bird: "bird.fill"
        case .reptile: "lizard.fill"
        case .hamster, .other: "pawprint.fill"
        }
    }

    var title: String {
        switch self {
        case .dog: String(localized: "강아지")
        case .cat: String(localized: "고양이")
        case .rabbit: String(localized: "토끼")
        case .hamster: String(localized: "햄스터")
        case .bird: String(localized: "새")
        case .reptile: String(localized: "파충류")
        case .other: String(localized: "기타")
        }
    }
}

extension Sex {
    var title: String {
        switch self {
        case .male: String(localized: "수컷")
        case .female: String(localized: "암컷")
        case .unknown: String(localized: "모름")
        }
    }
}

extension NeuterStatus {
    var title: String {
        switch self {
        case .yes: String(localized: "했어요")
        case .no: String(localized: "안 했어요")
        case .unknown: String(localized: "모름")
        }
    }
}
