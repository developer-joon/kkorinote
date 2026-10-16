import Foundation
import Testing
@testable import KkoriDomain

struct WeightUnitTests {
    @Test func kilogramsToPoundsRoundTrip() {
        let lb = WeightUnit.kg.convert(4.2, to: .lb)
        #expect(abs(lb - 9.259) < 0.001)
        #expect(abs(WeightUnit.lb.convert(lb, to: .kg) - 4.2) < 0.000_001)
    }

    @Test func gramsToKilograms() {
        #expect(WeightUnit.g.convert(4200, to: .kg) == 4.2)
    }

    @Test func displayPrecisionPerUnit() {
        #expect(WeightUnit.kg.fractionDigits == 2)
        #expect(WeightUnit.lb.fractionDigits == 1)
        #expect(WeightUnit.g.fractionDigits == 0)
    }

    @Test func formatsWithUnitSymbol() {
        let locale = Locale(identifier: "en_US")
        #expect(WeightUnit.kg.format(4.2, locale: locale) == "4.20 kg")
        #expect(WeightUnit.lb.format(9.259, locale: locale) == "9.3 lb")
        #expect(WeightUnit.g.format(4200.4, locale: locale) == "4,200 g")
    }
}
