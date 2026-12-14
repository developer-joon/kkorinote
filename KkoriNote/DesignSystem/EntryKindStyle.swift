import KkoriDomain
import SwiftUI
import UIKit

/// 기록 종류별 색 (1.1 다이어리 디자인). 아이콘은 `tint`, 원형·버튼 배경은 `tintBackground`.
/// 색만으로 구분하지 않는다: 항상 아이콘·이름과 함께 쓴다.
extension EntryKind {
    /// 라이트는 진한 색, 다크는 파스텔(어두운 배경에서 대비 확보).
    var tint: Color {
        let (tint, light) = palette
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: light) : UIColor(hex: tint) })
    }

    /// 라이트는 파스텔 배경, 다크는 진한 색을 옅게.
    var tintBackground: Color {
        let (tint, light) = palette
        return Color(UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: tint).withAlphaComponent(0.35) : UIColor(hex: light)
        })
    }

    private var palette: (tint: UInt32, background: UInt32) {
        switch self {
        case .meal: (0xB4482F, 0xFBE3D6)
        case .walk: (0x4E7A45, 0xE3EEDD)
        case .water: (0x3C6E91, 0xDDEBF5)
        case .potty: (0x8A6A38, 0xF1E6D4)
        case .weight, .measurement: (0x6B4F8A, 0xECE4F4)
        case .symptom, .heat: (0xA8434F, 0xF7DFE2)
        case .grooming: (0xA0577F, 0xF4E0EC)
        case .vaccination, .vetVisit, .dose: (0x2F7A7A, 0xDCEFEE)
        case .note: (0x6B5E57, 0xEFEAE6)
        }
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
}
