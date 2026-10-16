import CoreData
import Foundation

/// CloudKit은 고유 제약을 지원하지 않으므로, 원격 변경을 가져온 뒤 중복을 정리한다 (ADR-0002).
/// - 투약 이벤트: 결정적 ID가 같으면 1건으로. 완료가 건너뜀보다 우선, 완료끼리는 먼저 완료한 기록 유지.
/// - 기록: 같은 clientRequestID면 먼저 만든 기록 유지.
public enum Deduplicator {
    public static func run(in context: NSManagedObjectContext) throws {
        try dedupeDoseEvents(in: context)
        try dedupeEntries(in: context)
        try context.saveIfNeeded()
    }

    static func dedupeDoseEvents(in context: NSManagedObjectContext) throws {
        let events = try context.fetch(CDDoseEvent.fetchRequest())
        for group in Dictionary(grouping: events, by: \.id).values where group.count > 1 {
            let keeper = group.min { lhs, rhs in
                let lhsDone = lhs.status == .done, rhsDone = rhs.status == .done
                if lhsDone != rhsDone { return lhsDone }
                return (lhs.completedAt ?? .distantFuture) < (rhs.completedAt ?? .distantFuture)
            }!
            group.filter { $0 !== keeper }.forEach(context.delete)
        }
    }

    static func dedupeEntries(in context: NSManagedObjectContext) throws {
        let request = CDEntry.fetchRequest()
        request.predicate = NSPredicate(format: "clientRequestID != nil")
        let entries = try context.fetch(request)
        for group in Dictionary(grouping: entries, by: \.clientRequestID).values where group.count > 1 {
            let keeper = group.min { ($0.createdAt ?? .distantFuture) < ($1.createdAt ?? .distantFuture) }!
            group.filter { $0 !== keeper }.forEach(context.delete)
        }
    }
}
