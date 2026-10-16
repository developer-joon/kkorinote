import Foundation
import Testing
@testable import KkoriDomain

struct PseudonymizerTests {
    @Test func replacesPetAndPeopleNames() {
        let p = Pseudonymizer(petNames: ["콩이"], peopleNames: ["엄마", "김철수"])
        #expect(p.redact("콩이가 김철수랑 산책, 엄마가 밥 줌") == "[반려동물]가 [보호자]랑 산책, [보호자]가 밥 줌")
    }

    @Test func longerNamesFirstSoPartsDoNotLeak() {
        let p = Pseudonymizer(petNames: ["콩", "콩이"], peopleNames: [])
        #expect(p.redact("콩이 콩") == "[반려동물] [반려동물]")
    }

    @Test func removesContactLikeData() {
        let p = Pseudonymizer(petNames: [], peopleNames: [])
        #expect(p.redact("병원 010-1234-5678 a@b.com 칩 410123456789012") == "병원 [연락처] [이메일] 칩 [번호]")
    }

    @Test func caseInsensitiveForLatinNames() {
        let p = Pseudonymizer(petNames: ["Bean"], peopleNames: [])
        #expect(p.redact("bean ate. BEAN slept") == "[pet] ate. [pet] slept".replacingOccurrences(of: "[pet]", with: "[반려동물]"))
    }
}
