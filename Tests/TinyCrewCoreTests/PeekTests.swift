import CoreGraphics
import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct SessionWatchTests {
    let start = Date(timeIntervalSince1970: 50_000)

    func named(_ id: String, _ state: SessionState, repo: String = "alpha") -> AgentSession {
        var row = session(id, .claudeCode, state)
        row.repo = repo
        return row
    }

    @Test func theFirstListOnlySetsTheBaseline() {
        var watch = SessionWatch()
        #expect(watch.peeks(for: [named("a", .needsInput), named("b", .working)], now: start).isEmpty)
    }

    @Test func becomingInputFires() {
        var watch = SessionWatch()
        _ = watch.peeks(for: [named("a", .working)], now: start)
        let peeks = watch.peeks(for: [named("a", .needsInput)], now: start.addingTimeInterval(5))
        #expect(peeks == [Peek(kind: .needsInput, text: "alpha")])
        // Still waiting on the next list: nothing new to say.
        #expect(watch.peeks(for: [named("a", .needsInput)], now: start.addingTimeInterval(10)).isEmpty)
    }

    @Test func aSessionThatFirstAppearsWaitingFires() {
        var watch = SessionWatch()
        _ = watch.peeks(for: [], now: start)
        #expect(watch.peeks(for: [named("a", .needsInput, repo: "beta")], now: start).map(\.text) == ["beta"])
    }

    @Test func doneNeedsTwoMinutesOfWork() {
        var watch = SessionWatch()
        _ = watch.peeks(for: [named("a", .idle), named("b", .idle)], now: start)
        _ = watch.peeks(for: [named("a", .working), named("b", .working)], now: start)
        // One minute in, "a" stops: too short to be worth a peek.
        #expect(watch.peeks(for: [named("a", .idle), named("b", .working)], now: start.addingTimeInterval(60)).isEmpty)
        let peeks = watch.peeks(for: [named("a", .idle), named("b", .idle, repo: "beta")],
                                now: start.addingTimeInterval(120))
        #expect(peeks == [Peek(kind: .done, text: "beta")])
    }

    @Test func aStintOfWorkIsTimedFromItsOwnStart() {
        var watch = SessionWatch()
        _ = watch.peeks(for: [named("a", .working)], now: start)
        _ = watch.peeks(for: [named("a", .idle)], now: start.addingTimeInterval(30))
        _ = watch.peeks(for: [named("a", .working)], now: start.addingTimeInterval(100))
        // 130 s since the first stint began, but only 30 s into this one.
        #expect(watch.peeks(for: [named("a", .idle)], now: start.addingTimeInterval(130)).isEmpty)
    }

    @Test func aSessionThatVanishesDoesNotFire() {
        var watch = SessionWatch()
        _ = watch.peeks(for: [named("a", .working)], now: start)
        #expect(watch.peeks(for: [], now: start.addingTimeInterval(600)).isEmpty)
    }

    @Test func resetStartsFromANewBaseline() {
        var watch = SessionWatch()
        _ = watch.peeks(for: [named("a", .working)], now: start)
        watch.reset()
        #expect(watch.peeks(for: [named("a", .needsInput)], now: start.addingTimeInterval(5)).isEmpty)
    }

    @Test func inputComesLastSoItIsTheOneLeftShowing() {
        var watch = SessionWatch()
        _ = watch.peeks(for: [named("a", .working), named("b", .working)], now: start)
        let peeks = watch.peeks(for: [named("a", .needsInput), named("b", .idle, repo: "beta")],
                                now: start.addingTimeInterval(300))
        #expect(peeks.map(\.kind) == [.done, .needsInput])
    }
}

@Suite struct PowerRuleTests {
    func peek(_ old: PowerReading?, _ new: PowerReading) -> Peek? { PowerRule.peek(from: old, to: new) }
    func battery(_ percent: Int) -> PowerReading { PowerReading(onBattery: true, percent: percent) }
    func mains(_ percent: Int) -> PowerReading { PowerReading(onBattery: false, percent: percent) }

    @Test func chargerInAndOut() {
        #expect(peek(battery(78), mains(78)) == Peek(kind: .chargerConnected, text: "78%"))
        #expect(peek(mains(78), battery(78)) == Peek(kind: .chargerRemoved, text: "78%"))
        #expect(peek(nil, battery(78)) == nil)
        #expect(peek(battery(78), battery(77)) == nil)
    }

    @Test func lowBatteryFiresOnceAtEachThreshold() {
        #expect(peek(battery(21), battery(20)) == Peek(kind: .lowBattery, text: "Low 20%"))
        #expect(peek(battery(20), battery(19)) == nil)
        #expect(peek(battery(11), battery(10)) == Peek(kind: .lowBattery, text: "Low 10%", isCritical: true))
        #expect(peek(battery(10), battery(9)) == nil)
        // A jump across both says the lower one.
        #expect(peek(battery(25), battery(8))?.isCritical == true)
        // Charging never warns, whatever the level.
        #expect(peek(mains(21), mains(20)) == nil)
    }

    @Test func holdAndAnnouncement() {
        #expect(Peek(kind: .done, text: "alpha").hold == 2.4)
        #expect(Peek(kind: .needsInput, text: "alpha").hold == 3.2)
        #expect(Peek(kind: .lowBattery, text: "Low 10%", isCritical: true).hold == 3.2)
        #expect(Peek(kind: .lowBattery, text: "Low 20%").hold == 2.4)
        #expect(Peek(kind: .needsInput, text: "alpha").announcement == "alpha needs input")
        #expect(Peek(kind: .done, text: "alpha").announcement == "alpha finished")
        #expect(Peek(kind: .chargerConnected, text: "78%").announcement == "Charger connected, 78%")
        #expect(Peek(kind: .chargerRemoved, text: "78%").announcement == "On battery, 78%")
        #expect(Peek(kind: .lowBattery, text: "Low 20%").announcement == "Low battery, 20%")
    }
}

@Suite struct PeekArbiterTests {
    let done = Peek(kind: .done, text: "alpha")
    let input = Peek(kind: .needsInput, text: "beta")
    let charger = Peek(kind: .chargerConnected, text: "78%")
    let low = Peek(kind: .lowBattery, text: "Low 20%")
    let critical = Peek(kind: .lowBattery, text: "Low 10%", isCritical: true)

    @Test func showsForItsHoldThenClears() {
        var arbiter = PeekArbiter()
        arbiter.offer(done, at: 100)
        #expect(arbiter.current == done)
        #expect(arbiter.deadline == 102.4)
        arbiter.tick(at: 102.3)
        #expect(arbiter.current == done)
        arbiter.tick(at: 102.4)
        #expect(arbiter.current == nil)
        #expect(arbiter.deadline == nil)
    }

    @Test func aNewPeekReplacesTheCurrentOne() {
        var arbiter = PeekArbiter()
        arbiter.offer(done, at: 100)
        arbiter.offer(input, at: 101)
        #expect(arbiter.current == input)
        #expect(arbiter.deadline == 104.2)
    }

    @Test func whileASessionWaitsOnlyInputAndCriticalGetThrough() {
        var arbiter = PeekArbiter()
        for peek in [done, charger, low] {
            arbiter.offer(peek, at: 100, inputWaiting: true)
            #expect(arbiter.current == nil)
        }
        arbiter.offer(critical, at: 100, inputWaiting: true)
        #expect(arbiter.current == critical)
        arbiter.offer(input, at: 101, inputWaiting: true)
        #expect(arbiter.current == input)
    }

    @Test func nothingShowsWhenSwitchedOffOrWhileTheCardIsOpen() {
        var arbiter = PeekArbiter()
        arbiter.offer(input, at: 100, enabled: false)
        #expect(arbiter.current == nil)
        arbiter.offer(input, at: 100, cardOpen: true)
        #expect(arbiter.current == nil)
        arbiter.offer(input, at: 100)
        arbiter.clear()
        #expect(arbiter.current == nil)
        #expect(arbiter.deadline == nil)
    }
}

@Suite struct PeekLayoutTests {
    let notch = CGSize(width: 185, height: 32)

    @Test func earFitsItsContentWithinLimits() {
        // 8 clearance + content + 10 pad.
        #expect(IslandLayout.peekEar(contentWidth: 60) == 78)
        #expect(IslandLayout.peekEar(contentWidth: 20) == 64)
        #expect(IslandLayout.peekEar(contentWidth: 400) == 132)
    }

    @Test func collapsedPillTakesAnEarWidth() {
        #expect(IslandLayout.collapsed(notch: notch, rightEar: 0).width == 221)
        #expect(IslandLayout.collapsed(notch: notch, rightEar: 44)
                == IslandLayout.collapsed(notch: notch, rightEarShown: true))
        #expect(IslandLayout.collapsed(notch: notch, rightEar: 132) == CGRect(x: -36, y: 0, width: 353, height: 32))
    }
}
