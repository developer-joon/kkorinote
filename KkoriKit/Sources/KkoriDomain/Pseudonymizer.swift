import Foundation

/// AI로 보내기 전 가명화 (FR-AI-05, ADR-0005). 반려동물·사람 이름과 연락처·식별번호 형태의 값을 지운다.
public struct Pseudonymizer: Sendable {
    let petNames: [String]
    let peopleNames: [String]

    public init(petNames: [String], peopleNames: [String]) {
        // 긴 이름부터 바꿔야 "콩이"가 "콩"+"이"로 남지 않는다.
        self.petNames = petNames.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.sorted { $0.count > $1.count }
        self.peopleNames = peopleNames.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.sorted { $0.count > $1.count }
    }

    public func redact(_ text: String) -> String {
        var result = text
        for pattern in Self.patterns {
            result = result.replacing(pattern.regex) { _ in pattern.replacement }
        }
        for name in peopleNames {
            result = result.replacingOccurrences(of: name, with: "[보호자]", options: [.caseInsensitive])
        }
        for name in petNames {
            result = result.replacingOccurrences(of: name, with: "[반려동물]", options: [.caseInsensitive])
        }
        return result
    }

    private struct Pattern: @unchecked Sendable {
        let regex: Regex<Substring>
        let replacement: String
    }

    private static let patterns: [Pattern] = [
        Pattern(regex: try! Regex(#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#), replacement: "[이메일]"),
        // 동물등록번호(15자리)·마이크로칩 같은 긴 숫자를 전화번호보다 먼저 지운다.
        Pattern(regex: try! Regex(#"\d{12,}"#), replacement: "[번호]"),
        Pattern(regex: try! Regex(#"\+?\d{2,4}[- .]?\d{3,4}[- .]?\d{4}"#), replacement: "[연락처]"),
    ]
}
