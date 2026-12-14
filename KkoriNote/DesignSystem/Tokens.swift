import SwiftUI

/// 디자인 토큰. 색은 시스템 의미 색 + AccentColor(라이트 #B4482F, 다크 #F0A07A) + 라이트 크림 배경, 기록 종류별 색(EntryKindStyle).
nonisolated enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

nonisolated enum Radius {
    static let card: CGFloat = 16
    static let chip: CGFloat = 12
}

/// 최소 터치 영역 44pt (NFR-06).
nonisolated let minimumTapTarget: CGFloat = 44

extension Color {
    /// 라이트는 흰 카드, 다크는 시스템 색.
    static let cardBackground = Color(UIColor { $0.userInterfaceStyle == .dark ? .secondarySystemGroupedBackground : .white })
    /// 라이트는 크림(#FBF7F1), 다크는 시스템 색.
    static let screenBackground = Color(UIColor { $0.userInterfaceStyle == .dark ? .systemGroupedBackground : UIColor(red: 0xFB / 255, green: 0xF7 / 255, blue: 0xF1 / 255, alpha: 1) })
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.cardBackground, in: .rect(cornerRadius: Radius.card))
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }

    /// 목록 배경을 크림 화면 배경으로. 시트에 번지지 않도록 List에 바로 붙이고 `.sheet`보다 앞에 둔다.
    func diaryListBackground() -> some View {
        scrollContentBackground(.hidden).background(Color.screenBackground)
    }

    /// 숫자 키패드에는 닫기 키가 없어 키보드 위에 "완료"를 둔다.
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("완료") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }
}
