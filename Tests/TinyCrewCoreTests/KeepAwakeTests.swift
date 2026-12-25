import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct KeepAwakeTests {
    let mains = PowerReading(onBattery: false, percent: 50)

    @Test func holdsWhileAnAgentWorksAndLingersAfter() {
        var rule = KeepAwakeRule()
        rule.update(enabled: true, working: false, power: mains, at: 0)
        #expect(!rule.isHolding)
        rule.update(enabled: true, working: true, power: mains, at: 10)
        #expect(rule.isHolding)
        #expect(rule.deadline == nil)
        // The agent stops: stay awake two more minutes in case the next turn starts.
        rule.update(enabled: true, working: false, power: mains, at: 100)
        #expect(rule.isHolding)
        #expect(rule.deadline == 220)
        rule.update(enabled: true, working: false, power: mains, at: 219)
        #expect(rule.isHolding)
        rule.update(enabled: true, working: false, power: mains, at: 220)
        #expect(!rule.isHolding)
        #expect(rule.deadline == nil)
    }

    @Test func workResumingCancelsTheRelease() {
        var rule = KeepAwakeRule()
        rule.update(enabled: true, working: true, power: mains, at: 0)
        rule.update(enabled: true, working: false, power: mains, at: 100)
        rule.update(enabled: true, working: true, power: mains, at: 150)
        #expect(rule.isHolding)
        #expect(rule.deadline == nil)
        rule.update(enabled: true, working: false, power: mains, at: 300)
        #expect(rule.isHolding)
        #expect(rule.deadline == 420)
    }

    @Test func offMeansOff() {
        var rule = KeepAwakeRule()
        rule.update(enabled: false, working: true, power: mains, at: 0)
        #expect(!rule.isHolding)
        rule.update(enabled: true, working: true, power: mains, at: 1)
        rule.update(enabled: false, working: true, power: mains, at: 2)
        #expect(!rule.isHolding)
        #expect(rule.deadline == nil)
    }

    @Test func aLowBatteryIsNotDrainedFurther() {
        var rule = KeepAwakeRule()
        rule.update(enabled: true, working: true, power: PowerReading(onBattery: true, percent: 20), at: 0)
        #expect(rule.isHolding)
        rule.update(enabled: true, working: true, power: PowerReading(onBattery: true, percent: 19), at: 1)
        #expect(!rule.isHolding)
        // On the charger the level does not matter, and a Mac with no battery reads nil.
        rule.update(enabled: true, working: true, power: PowerReading(onBattery: false, percent: 5), at: 2)
        #expect(rule.isHolding)
        rule.update(enabled: true, working: true, power: nil, at: 3)
        #expect(rule.isHolding)
    }
}
