import Foundation

/// 타임라인 기록 유형 (FEATURE_SPEC §3.1).
/// 체중·접종은 기록 자체가 원천이다. 투약(`dose`)은 투약 이벤트를 타임라인에 보여주기 위한 사본이며
/// 투약 이벤트와 같은 ID(clientRequestID)를 써서 여러 기기에서 만들어져도 하나로 합쳐진다.
public enum EntryKind: String, Codable, CaseIterable, Sendable {
    case meal, water, walk, potty, weight, measurement, symptom, grooming, heat, note, vaccination, vetVisit, dose
}

public enum EntryPayload: Codable, Hashable, Sendable {
    case meal(Meal)
    case water(Water)
    case walk(Walk)
    case potty(Potty)
    case weight(Weight)
    case measurement(Measurement)
    case symptom(Symptom)
    case grooming(Grooming)
    case heat(Heat)
    case note(Note)
    case vaccination(Vaccination)
    case vetVisit(VetVisit)
    case dose(Dose)

    public var kind: EntryKind {
        switch self {
        case .meal: .meal
        case .water: .water
        case .walk: .walk
        case .potty: .potty
        case .weight: .weight
        case .measurement: .measurement
        case .symptom: .symptom
        case .grooming: .grooming
        case .heat: .heat
        case .note: .note
        case .vaccination: .vaccination
        case .vetVisit: .vetVisit
        case .dose: .dose
        }
    }

    /// 검색용 비정형 텍스트(메모 제외). 저장 시 `searchText`로 비정규화된다.
    public var searchableText: String {
        switch self {
        case .measurement(let m): m.name
        case .symptom(let s): ([s.otherDescription] + s.signs.map(\.rawValue)).compactMap { $0 }.joined(separator: " ")
        case .note(let n): n.title ?? ""
        case .vaccination(let v): [v.name, v.lotNumber].compactMap { $0 }.joined(separator: " ")
        case .vetVisit(let v): [v.diagnosis, v.treatment].compactMap { $0 }.joined(separator: " ")
        case .dose(let d): d.medicationName
        default: ""
        }
    }
}

public extension EntryPayload {
    enum FoodType: String, Codable, CaseIterable, Sendable { case dry, wet, treat, other }
    enum EatenPortion: String, Codable, CaseIterable, Sendable { case all, most, half, little, refused }

    struct Meal: Codable, Hashable, Sendable {
        public var food: FoodType
        public var amount: Double?
        public var amountUnit: String?
        public var eaten: EatenPortion?
        public init(food: FoodType = .dry, amount: Double? = nil, amountUnit: String? = nil, eaten: EatenPortion? = nil) {
            self.food = food; self.amount = amount; self.amountUnit = amountUnit; self.eaten = eaten
        }
    }

    struct Water: Codable, Hashable, Sendable {
        public var milliliters: Double?
        public init(milliliters: Double? = nil) { self.milliliters = milliliters }
    }

    enum Activity: String, Codable, CaseIterable, Sendable { case walk, run, play, other }

    struct Walk: Codable, Hashable, Sendable {
        public var activity: Activity
        public var durationMinutes: Int?
        public var distanceKm: Double?
        public init(activity: Activity = .walk, durationMinutes: Int? = 30, distanceKm: Double? = nil) {
            self.activity = activity; self.durationMinutes = durationMinutes; self.distanceKm = distanceKm
        }
    }

    enum PottyType: String, Codable, CaseIterable, Sendable { case poop, pee }
    enum PottyCondition: String, Codable, CaseIterable, Sendable { case normal, soft, diarrhea, constipated, bloody, other }

    struct Potty: Codable, Hashable, Sendable {
        public var type: PottyType
        public var condition: PottyCondition
        public var color: String?
        public init(type: PottyType = .poop, condition: PottyCondition = .normal, color: String? = nil) {
            self.type = type; self.condition = condition; self.color = color
        }
    }

    enum WeighMethod: String, Codable, CaseIterable, Sendable { case home, clinic }

    struct Weight: Codable, Hashable, Sendable {
        public var value: Double
        public var unit: WeightUnit
        public var method: WeighMethod
        /// 그래프에서 제외(삭제 아님, FR-WGT-04).
        public var excludedFromChart: Bool
        public init(value: Double, unit: WeightUnit, method: WeighMethod = .home, excludedFromChart: Bool = false) {
            self.value = value; self.unit = unit; self.method = method; self.excludedFromChart = excludedFromChart
        }
        public func kilograms() -> Double { unit.convert(value, to: .kg) }
    }

    struct Measurement: Codable, Hashable, Sendable {
        public static let temperatureName = "temperature"
        public var name: String
        public var value: Double
        public var unit: String
        public init(name: String, value: Double, unit: String) {
            self.name = name; self.value = value; self.unit = unit
        }
    }

    enum SymptomSign: String, Codable, CaseIterable, Sendable {
        case vomiting, cough, lowAppetite, lethargy, itching, limping, other
    }

    struct Symptom: Codable, Hashable, Sendable {
        public var signs: [SymptomSign]
        public var otherDescription: String?
        /// 보호자 체감 1~3. 의학적 중증도가 아니다.
        public var severity: Int?
        public var durationMinutes: Int?
        public init(signs: [SymptomSign], otherDescription: String? = nil, severity: Int? = nil, durationMinutes: Int? = nil) {
            self.signs = signs; self.otherDescription = otherDescription
            self.severity = severity.map { min(max($0, 1), 3) }
            self.durationMinutes = durationMinutes
        }
    }

    enum GroomingItem: String, Codable, CaseIterable, Sendable { case bath, haircut, nails, teeth, ears, other }

    struct Grooming: Codable, Hashable, Sendable {
        public var items: [GroomingItem]
        public init(items: [GroomingItem] = [.bath]) { self.items = items }
    }

    enum HeatPhase: String, Codable, CaseIterable, Sendable { case start, ongoing, end }

    struct Heat: Codable, Hashable, Sendable {
        public var phase: HeatPhase
        public init(phase: HeatPhase = .start) { self.phase = phase }
    }

    struct Note: Codable, Hashable, Sendable {
        public var title: String?
        public init(title: String? = nil) { self.title = title }
    }

    struct Vaccination: Codable, Hashable, Sendable {
        public var name: String
        /// 사용자가 입력한 다음 예정일. 앱은 일정을 제안하지 않는다 (FR-VET-01).
        public var nextDue: LocalDate?
        public var lotNumber: String?
        public var providerID: UUID?
        public init(name: String, nextDue: LocalDate? = nil, lotNumber: String? = nil, providerID: UUID? = nil) {
            self.name = name; self.nextDue = nextDue; self.lotNumber = lotNumber; self.providerID = providerID
        }
    }

    enum VisitType: String, Codable, CaseIterable, Sendable { case checkup, illness, dental, grooming, surgery, other }

    struct VetVisit: Codable, Hashable, Sendable {
        public var type: VisitType
        public var appointmentID: UUID?
        public var providerID: UUID?
        /// 보호자가 들은 대로 적은 내용. 앱이 해석하지 않는다.
        public var diagnosis: String?
        public var treatment: String?
        public var cost: Decimal?
        public var currencyCode: String
        public init(type: VisitType = .checkup, appointmentID: UUID? = nil, providerID: UUID? = nil,
                    diagnosis: String? = nil, treatment: String? = nil, cost: Decimal? = nil, currencyCode: String = "KRW") {
            self.type = type; self.appointmentID = appointmentID; self.providerID = providerID
            self.diagnosis = diagnosis; self.treatment = treatment; self.cost = cost; self.currencyCode = currencyCode
        }
    }

    struct Dose: Codable, Hashable, Sendable {
        public var doseEventID: UUID
        public var medicationID: UUID
        public var medicationName: String
        public var amount: Double
        public var unit: String
        public var status: RecordedDoseStatus
        public var scheduledAt: Date?
        public var skipReason: String?
        public init(doseEventID: UUID, medicationID: UUID, medicationName: String, amount: Double, unit: String,
                    status: RecordedDoseStatus, scheduledAt: Date?, skipReason: String? = nil) {
            self.doseEventID = doseEventID; self.medicationID = medicationID; self.medicationName = medicationName
            self.amount = amount; self.unit = unit; self.status = status; self.scheduledAt = scheduledAt; self.skipReason = skipReason
        }
    }
}
