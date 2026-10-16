import Foundation
import KkoriDomain

/// 기록 입력 폼 상태. 유형별 입력값을 모두 들고 있다가 저장 시 해당 유형의 payload로 만든다.
struct EntryForm: Equatable {
    var food: EntryPayload.FoodType = .dry
    var mealAmount: Double?
    var mealUnit = "g"
    var eaten: EntryPayload.EatenPortion?

    var waterML: Double?

    var activity: EntryPayload.Activity = .walk
    var durationMinutes: Int? = 30
    var distanceKm: Double?

    var pottyType: EntryPayload.PottyType = .poop
    var pottyCondition: EntryPayload.PottyCondition = .normal
    var pottyColor = ""

    var weightValue: Double?
    var weightUnit: WeightUnit = .kg
    var weighMethod: EntryPayload.WeighMethod = .home
    var excludedFromChart = false

    var measurementIsTemperature = true
    var measurementName = ""
    var measurementValue: Double?
    var measurementUnit = "°C"

    var signs: Set<EntryPayload.SymptomSign> = []
    var otherSign = ""
    var severity = 1
    var symptomDurationMinutes: Int?

    var groomingItems: Set<EntryPayload.GroomingItem> = [.bath]

    var heatPhase: EntryPayload.HeatPhase = .start

    var noteTitle = ""

    var vaccineName = ""
    var hasNextDue = false
    var nextDue = Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date()
    var lotNumber = ""

    var visitType: EntryPayload.VisitType = .checkup
    var diagnosis = ""
    var treatment = ""
    var cost: Decimal?

    init(defaultWeightUnit: WeightUnit = .kg) {
        weightUnit = defaultWeightUnit
    }

    init(payload: EntryPayload, defaultWeightUnit: WeightUnit) {
        self.init(defaultWeightUnit: defaultWeightUnit)
        switch payload {
        case .meal(let m): food = m.food; mealAmount = m.amount; mealUnit = m.amountUnit ?? "g"; eaten = m.eaten
        case .water(let w): waterML = w.milliliters
        case .walk(let w): activity = w.activity; durationMinutes = w.durationMinutes; distanceKm = w.distanceKm
        case .potty(let p): pottyType = p.type; pottyCondition = p.condition; pottyColor = p.color ?? ""
        case .weight(let w): weightValue = w.value; weightUnit = w.unit; weighMethod = w.method; excludedFromChart = w.excludedFromChart
        case .measurement(let m):
            measurementIsTemperature = m.name == EntryPayload.Measurement.temperatureName
            measurementName = measurementIsTemperature ? "" : m.name
            measurementValue = m.value; measurementUnit = m.unit
        case .symptom(let s):
            signs = Set(s.signs); otherSign = s.otherDescription ?? ""; severity = s.severity ?? 1; symptomDurationMinutes = s.durationMinutes
        case .grooming(let g): groomingItems = Set(g.items)
        case .heat(let h): heatPhase = h.phase
        case .note(let n): noteTitle = n.title ?? ""
        case .vaccination(let v):
            vaccineName = v.name; lotNumber = v.lotNumber ?? ""
            if let due = v.nextDue {
                hasNextDue = true
                nextDue = due.startOfDay(in: .current)
            }
        case .vetVisit(let v):
            visitType = v.type; diagnosis = v.diagnosis ?? ""; treatment = v.treatment ?? ""; cost = v.cost
        case .dose:
            break
        }
    }

    /// 입력이 불완전하면 nil (저장 버튼 비활성).
    func payload(for kind: EntryKind) -> EntryPayload? {
        switch kind {
        case .meal:
            return .meal(.init(food: food, amount: mealAmount, amountUnit: mealAmount == nil ? nil : mealUnit, eaten: eaten))
        case .water:
            return .water(.init(milliliters: waterML))
        case .walk:
            return .walk(.init(activity: activity, durationMinutes: durationMinutes, distanceKm: distanceKm))
        case .potty:
            return .potty(.init(type: pottyType, condition: pottyCondition, color: pottyColor.nilIfBlank))
        case .weight:
            guard let weightValue, weightValue > 0 else { return nil }
            return .weight(.init(value: weightValue, unit: weightUnit, method: weighMethod, excludedFromChart: excludedFromChart))
        case .measurement:
            guard let measurementValue else { return nil }
            if measurementIsTemperature {
                return .measurement(.init(name: EntryPayload.Measurement.temperatureName, value: measurementValue, unit: measurementUnit))
            }
            guard let name = measurementName.nilIfBlank else { return nil }
            return .measurement(.init(name: name, value: measurementValue, unit: measurementUnit))
        case .symptom:
            guard !signs.isEmpty || otherSign.nilIfBlank != nil else { return nil }
            let ordered = EntryPayload.SymptomSign.allCases.filter(signs.contains)
            return .symptom(.init(signs: ordered, otherDescription: otherSign.nilIfBlank, severity: severity, durationMinutes: symptomDurationMinutes))
        case .grooming:
            guard !groomingItems.isEmpty else { return nil }
            return .grooming(.init(items: EntryPayload.GroomingItem.allCases.filter(groomingItems.contains)))
        case .heat:
            return .heat(.init(phase: heatPhase))
        case .note:
            return .note(.init(title: noteTitle.nilIfBlank))
        case .vaccination:
            guard let name = vaccineName.nilIfBlank else { return nil }
            return .vaccination(.init(name: name, nextDue: hasNextDue ? LocalDate(nextDue, in: .current) : nil, lotNumber: lotNumber.nilIfBlank))
        case .vetVisit:
            return .vetVisit(.init(type: visitType, diagnosis: diagnosis.nilIfBlank, treatment: treatment.nilIfBlank, cost: cost))
        case .dose:
            // 투약 기록은 약 화면에서만 만든다.
            return nil
        }
    }
}

extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
