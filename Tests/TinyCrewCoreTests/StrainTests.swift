import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct StrainTests {
    let calm = SystemStrain()

    @Test func nothingToSayWhenAllIsWell() {
        #expect(calm.word == nil)
        #expect(calm.spoken == nil)
        #expect(SystemStrain(thermal: .fair).word == nil)
        #expect(StrainRule.peek(from: calm, to: SystemStrain(thermal: .fair)) == nil)
    }

    @Test func heatFiresWhenItStartsAndAgainWhenItTurnsCritical() {
        let serious = SystemStrain(thermal: .serious)
        let critical = SystemStrain(thermal: .critical)
        #expect(serious.word == "Hot")
        #expect(StrainRule.peek(from: calm, to: serious) == Peek(kind: .hot, text: "Running hot"))
        #expect(StrainRule.peek(from: serious, to: critical) == Peek(kind: .hot, text: "Running hot", isCritical: true))
        // Cooling down, or staying where it is, is not news.
        #expect(StrainRule.peek(from: critical, to: serious) == nil)
        #expect(StrainRule.peek(from: serious, to: serious) == nil)
        #expect(StrainRule.peek(from: serious, to: calm) == nil)
    }

    @Test func memoryFiresWhenPressureStarts() {
        let low = SystemStrain(memoryLow: true)
        #expect(low.word == "Memory")
        #expect(StrainRule.peek(from: calm, to: low) == Peek(kind: .memoryLow, text: "Memory low"))
        #expect(StrainRule.peek(from: low, to: low) == nil)
        #expect(StrainRule.peek(from: low, to: calm) == nil)
    }

    @Test func heatIsNamedFirstWhenBothHold() {
        let both = SystemStrain(thermal: .serious, memoryLow: true)
        #expect(both.word == "Hot")
        #expect(both.spoken == "The Mac is running hot and memory is low")
        #expect(StrainRule.peek(from: SystemStrain(memoryLow: true), to: both)?.kind == .hot)
        #expect(Peek(kind: .hot, text: "Running hot").announcement == "The Mac is running hot")
        #expect(Peek(kind: .memoryLow, text: "Memory low").announcement == "Memory is running low")
    }
}
