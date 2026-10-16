import CryptoKit
import Foundation

/// 투약 이벤트의 결정적 ID (FR-MED-05). 같은 일정·같은 예정 시각이면 어느 기기에서 만들어도 같은 ID가 되어
/// 동기화 병합 시 중복을 제거할 수 있다. 예정 시각은 초 단위로 내림한다.
public enum DoseEventID {
    public static func make(scheduleID: UUID, scheduledAt: Date) -> UUID {
        let seconds = Int64(scheduledAt.timeIntervalSince1970.rounded(.down))
        let key = "kkori.dose:\(scheduleID.uuidString.lowercased()):\(seconds)"
        var bytes = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50 // version 5 형식
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 4122 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
