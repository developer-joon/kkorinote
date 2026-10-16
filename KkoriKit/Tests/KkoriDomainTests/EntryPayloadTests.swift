import Foundation
import Testing
@testable import KkoriDomain

struct EntryPayloadTests {
    @Test func codableRoundTripKeepsKind() throws {
        let payloads: [EntryPayload] = [
            .meal(.init(food: .wet, amount: 80, amountUnit: "g", eaten: .most)),
            .weight(.init(value: 4.2, unit: .kg)),
            .vaccination(.init(name: "DHPPL", nextDue: LocalDate(year: 2027, month: 10, day: 1))),
            .vetVisit(.init(type: .illness, cost: Decimal(string: "35000.5"))),
        ]
        for payload in payloads {
            let data = try JSONEncoder().encode(payload)
            let decoded = try JSONDecoder().decode(EntryPayload.self, from: data)
            #expect(decoded == payload)
            #expect(decoded.kind == payload.kind)
        }
    }

    @Test func symptomSeverityIsClampedToOneThroughThree() {
        #expect(EntryPayload.Symptom(signs: [.cough], severity: 7).severity == 3)
        #expect(EntryPayload.Symptom(signs: [.cough], severity: 0).severity == 1)
    }

    @Test func changeLogKeepsMostRecentTwenty() {
        var log: [ChangeLogItem] = []
        for i in 0..<25 {
            log = ChangeLog.appending(.init(at: Date(timeIntervalSince1970: Double(i)), by: nil, fields: ["note"]), to: log)
        }
        #expect(log.count == 20)
        #expect(log.first?.at == Date(timeIntervalSince1970: 5))
    }
}
