/// 반려동물 종류 (FR-PET-01). `other`는 사용자가 직접 입력한 이름을 Pet에 함께 저장한다.
public enum Species: String, Codable, CaseIterable, Sendable {
    case dog, cat, rabbit, hamster, bird, reptile, other
}

public enum Sex: String, Codable, CaseIterable, Sendable {
    case male, female, unknown
}

public enum NeuterStatus: String, Codable, CaseIterable, Sendable {
    case yes, no, unknown
}
