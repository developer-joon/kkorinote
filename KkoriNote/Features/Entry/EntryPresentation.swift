import Foundation
import KkoriDomain
import SwiftUI

extension EntryKind {
    var title: String {
        switch self {
        case .meal: String(localized: "식사")
        case .water: String(localized: "물")
        case .walk: String(localized: "산책·운동")
        case .potty: String(localized: "배변")
        case .weight: String(localized: "체중")
        case .measurement: String(localized: "측정")
        case .symptom: String(localized: "증상·관찰")
        case .grooming: String(localized: "미용·위생")
        case .heat: String(localized: "발정·생리")
        case .note: String(localized: "메모")
        case .vaccination: String(localized: "예방접종")
        case .vetVisit: String(localized: "병원 방문")
        case .dose: String(localized: "투약")
        }
    }

    var symbolName: String {
        switch self {
        case .meal: "fork.knife"
        case .water: "drop.fill"
        case .walk: "figure.walk"
        case .potty: "leaf.fill"
        case .weight: "scalemass.fill"
        case .measurement: "thermometer.medium"
        case .symptom: "eye.fill"
        case .grooming: "scissors"
        case .heat: "heart.circle.fill"
        case .note: "note.text"
        case .vaccination: "syringe.fill"
        case .vetVisit: "cross.case.fill"
        case .dose: "pills.fill"
        }
    }

    /// 1탭 빠른 기록이 가능한 유형 (FR-ENT-02).
    static let quickLoggable: [EntryKind] = [.meal, .walk, .potty, .water, .grooming]

    /// 빠른 기록 기본값. 같은 유형의 마지막 값이 있으면 그것을 쓴다.
    func defaultPayload(last: EntryPayload?) -> EntryPayload? {
        if let last, last.kind == self {
            switch last {
            case .meal, .walk, .grooming, .water: return last
            default: break
            }
        }
        switch self {
        case .meal: return .meal(.init())
        case .water: return .water(.init())
        case .walk: return .walk(.init())
        case .potty: return .potty(.init())
        case .grooming: return .grooming(.init())
        case .note: return .note(.init())
        case .heat: return .heat(.init())
        case .weight, .measurement, .symptom, .vaccination, .vetVisit, .dose: return nil
        }
    }
}

extension EntryPayload {
    /// 타임라인 한 줄 요약.
    func summary(weightUnit: WeightUnit) -> String {
        switch self {
        case .meal(let m):
            var parts = [m.food.title]
            if let amount = m.amount { parts.append("\(amount.formatted())\(m.amountUnit ?? "")") }
            if let eaten = m.eaten { parts.append(eaten.title) }
            return parts.joined(separator: " · ")
        case .water(let w):
            return w.milliliters.map { "\($0.formatted()) ml" } ?? String(localized: "물 마심")
        case .walk(let w):
            var parts = [w.activity.title]
            if let minutes = w.durationMinutes { parts.append(String(localized: "\(minutes)분")) }
            if let km = w.distanceKm { parts.append("\(km.formatted()) km") }
            return parts.joined(separator: " · ")
        case .potty(let p):
            return "\(p.type.title) · \(p.condition.title)"
        case .weight(let w):
            return weightUnit.format(w.unit.convert(w.value, to: weightUnit))
        case .measurement(let m):
            let name = m.name == Measurement.temperatureName ? String(localized: "체온") : m.name
            return "\(name) \(m.value.formatted()) \(m.unit)"
        case .symptom(let s):
            var titles = s.signs.filter { $0 != .other }.map(\.title)
            if let other = s.otherDescription, !other.isEmpty { titles.append(other) }
            return titles.joined(separator: ", ")
        case .grooming(let g):
            return g.items.map(\.title).joined(separator: ", ")
        case .heat(let h):
            return h.phase.title
        case .note(let n):
            return n.title ?? String(localized: "메모")
        case .vaccination(let v):
            return v.name
        case .vetVisit(let v):
            return [v.type.title, v.diagnosis].compactMap { $0 }.joined(separator: " · ")
        case .dose(let d):
            let status = d.status == .done ? String(localized: "완료") : String(localized: "건너뜀")
            return "\(d.medicationName) \(d.amount.formatted()) \(d.unit) · \(status)"
        }
    }
}

extension EntryPayload.FoodType {
    var title: String {
        switch self {
        case .dry: String(localized: "사료")
        case .wet: String(localized: "습식")
        case .treat: String(localized: "간식")
        case .other: String(localized: "기타")
        }
    }
}

extension EntryPayload.EatenPortion {
    var title: String {
        switch self {
        case .all: String(localized: "다 먹음")
        case .most: String(localized: "대부분")
        case .half: String(localized: "절반")
        case .little: String(localized: "조금")
        case .refused: String(localized: "거부")
        }
    }
}

extension EntryPayload.Activity {
    var title: String {
        switch self {
        case .walk: String(localized: "산책")
        case .run: String(localized: "달리기")
        case .play: String(localized: "놀이")
        case .other: String(localized: "기타 운동")
        }
    }
}

extension EntryPayload.PottyType {
    var title: String {
        switch self {
        case .poop: String(localized: "대변")
        case .pee: String(localized: "소변")
        }
    }
}

extension EntryPayload.PottyCondition {
    var title: String {
        switch self {
        case .normal: String(localized: "정상")
        case .soft: String(localized: "무름")
        case .diarrhea: String(localized: "설사")
        case .constipated: String(localized: "변비")
        case .bloody: String(localized: "혈변")
        case .other: String(localized: "기타")
        }
    }
}

extension EntryPayload.WeighMethod {
    var title: String {
        switch self {
        case .home: String(localized: "집에서")
        case .clinic: String(localized: "병원에서")
        }
    }
}

extension EntryPayload.SymptomSign {
    var title: String {
        switch self {
        case .vomiting: String(localized: "구토")
        case .cough: String(localized: "기침")
        case .lowAppetite: String(localized: "식욕 저하")
        case .lethargy: String(localized: "무기력")
        case .itching: String(localized: "가려움")
        case .limping: String(localized: "절뚝임")
        case .other: String(localized: "기타")
        }
    }
}

extension EntryPayload.GroomingItem {
    var title: String {
        switch self {
        case .bath: String(localized: "목욕")
        case .haircut: String(localized: "미용")
        case .nails: String(localized: "발톱")
        case .teeth: String(localized: "양치")
        case .ears: String(localized: "귀 청소")
        case .other: String(localized: "기타")
        }
    }
}

extension EntryPayload.HeatPhase {
    var title: String {
        switch self {
        case .start: String(localized: "시작")
        case .ongoing: String(localized: "진행 중")
        case .end: String(localized: "종료")
        }
    }
}

extension EntryPayload.VisitType {
    var title: String {
        switch self {
        case .checkup: String(localized: "검진")
        case .illness: String(localized: "진료")
        case .dental: String(localized: "치과")
        case .grooming: String(localized: "미용")
        case .surgery: String(localized: "수술")
        case .other: String(localized: "기타")
        }
    }
}
