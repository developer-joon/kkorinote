import Foundation

/// 실행 사이 iCloud 계정 변경 판단 (FR-SYN-04). `FileManager.ubiquityIdentityToken` 을 아카이브한 값을 비교한다.
/// 로그아웃 상태는 빈 Data로 저장한다.
public enum AccountIdentity {
    /// 한 계정에서 다른 계정으로 바뀐 경우만 변경으로 본다. 처음 실행, 로그인, 로그아웃은 변경이 아니다.
    public static func changed(previous: Data?, current: Data) -> Bool {
        guard let previous, !previous.isEmpty, !current.isEmpty, previous != current else { return false }
        // 바이트가 달라도 같은 토큰일 수 있다(아카이브 형식 변화). Apple 권장대로 풀어서 isEqual로 비교한다.
        guard let old = unarchive(previous), let new = unarchive(current) else { return true }
        return !old.isEqual(new)
    }

    public static func archive(_ token: (any NSCoding)?) -> Data {
        guard let token else { return Data() }
        return (try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: false)) ?? Data()
    }

    static func unarchive(_ data: Data) -> NSObject? {
        guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        unarchiver.requiresSecureCoding = false
        defer { unarchiver.finishDecoding() }
        return unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? NSObject
    }
}
