import Foundation
import Testing
@testable import KkoriPersistence

/// 실행 사이 iCloud 계정 변경 판단 (FR-SYN-04).
struct AccountIdentityTests {
    func token(_ value: String) -> Data {
        try! NSKeyedArchiver.archivedData(withRootObject: value as NSString, requiringSecureCoding: false)
    }

    @Test func firstLaunchIsNotAChange() {
        #expect(!AccountIdentity.changed(previous: nil, current: token("A")))
    }

    @Test func sameAccountIsNotAChange() {
        #expect(!AccountIdentity.changed(previous: token("A"), current: token("A")))
    }

    @Test func differentAccountIsAChange() {
        #expect(AccountIdentity.changed(previous: token("A"), current: token("B")))
    }

    @Test func signingInFromSignedOutIsNotAChange() {
        #expect(!AccountIdentity.changed(previous: Data(), current: token("A")))
    }

    @Test func signingOutIsNotAChange() {
        #expect(!AccountIdentity.changed(previous: token("A"), current: Data()))
    }

    @Test func differentBytesForEqualTokensIsNotAChange() throws {
        // 아카이브 형식이 달라도(예: OS 업데이트) 같은 토큰이면 변경이 아니다.
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.outputFormat = .xml
        archiver.encode("A" as NSString, forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()
        #expect(archiver.encodedData != token("A"))
        #expect(!AccountIdentity.changed(previous: archiver.encodedData, current: token("A")))
    }

    @Test func unreadableArchivesWithDifferentBytesCountAsChange() {
        #expect(AccountIdentity.changed(previous: Data("x".utf8), current: Data("y".utf8)))
    }
}
