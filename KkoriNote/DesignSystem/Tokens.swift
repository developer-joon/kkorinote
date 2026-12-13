import SwiftUI

/// 디자인 토큰. 색은 시스템 의미 색 + AccentColor(라이트 #B4582B 4.8:1, 다크 #F0A07A 8.1:1)만 쓴다.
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
    static let cardBackground = Color(.secondarySystemGroupedBackground)
    static let screenBackground = Color(.systemGroupedBackground)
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
