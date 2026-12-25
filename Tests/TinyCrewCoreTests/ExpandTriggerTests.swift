import Testing
@testable import TinyCrewCore

@Suite struct ExpandTriggerTests {
    @Test func aQuickPassDoesNotOpen() {
        var trigger = ExpandTrigger()
        trigger.pointer(inside: true, at: 0)
        trigger.pointer(inside: false, at: 0.03)
        #expect(trigger.deadline == nil)
        trigger.tick(at: 1)
        #expect(!trigger.isExpanded)
    }

    @Test func dwellingOpens() {
        var trigger = ExpandTrigger()
        trigger.pointer(inside: true, at: 10)
        trigger.pointer(inside: true, at: 10.1)   // moving inside does not restart the dwell
        #expect(trigger.deadline == 10.18)
        trigger.tick(at: 10.17)
        #expect(!trigger.isExpanded)
        trigger.tick(at: 10.18)
        #expect(trigger.isExpanded)
        #expect(!trigger.isPinned)
    }

    @Test func leavingClosesAfterTheGracePeriod() {
        var trigger = ExpandTrigger()
        trigger.pointer(inside: true, at: 0)
        trigger.tick(at: 0.18)
        trigger.pointer(inside: false, at: 1)
        #expect(trigger.deadline == 1.16)
        trigger.tick(at: 1.1)
        #expect(trigger.isExpanded)
        trigger.tick(at: 1.16)
        #expect(!trigger.isExpanded)
    }

    @Test func comingBackWithinTheGracePeriodKeepsItOpen() {
        var trigger = ExpandTrigger()
        trigger.pointer(inside: true, at: 0)
        trigger.tick(at: 0.18)
        trigger.pointer(inside: false, at: 1)
        trigger.pointer(inside: true, at: 1.1)
        #expect(trigger.deadline == nil)
        trigger.tick(at: 5)
        #expect(trigger.isExpanded)
    }

    @Test func aClickOpensAtOnceAndPins() {
        var trigger = ExpandTrigger()
        trigger.click()
        #expect(trigger.isExpanded && trigger.isPinned)
        trigger.pointer(inside: false, at: 1)
        trigger.tick(at: 60)
        #expect(trigger.isExpanded)
        trigger.dismiss()
        #expect(!trigger.isExpanded && !trigger.isPinned)
    }

    @Test func aClickPinsAHoverOpenedIsland() {
        var trigger = ExpandTrigger()
        trigger.pointer(inside: true, at: 0)
        trigger.tick(at: 0.18)
        trigger.pointer(inside: false, at: 1)
        trigger.click()
        trigger.tick(at: 60)
        #expect(trigger.isExpanded)
    }

    @Test func hoverIsIgnoredWhileSomethingElseOwnsThePointer() {
        var trigger = ExpandTrigger()
        trigger.pointer(inside: true, at: 0)
        trigger.tick(at: 0.18, hoverAllowed: false)
        #expect(!trigger.isExpanded)
        #expect(trigger.deadline == nil)
    }
}
