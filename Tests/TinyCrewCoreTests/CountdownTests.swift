import CoreGraphics
import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct CountdownTests {
    let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func countsDownToZeroAndStopsThere() {
        let timer = Countdown(minutes: 25, from: start)
        #expect(timer.remaining(at: start) == 1500)
        #expect(timer.remaining(at: start.addingTimeInterval(1499)) == 1)
        #expect(timer.remaining(at: start.addingTimeInterval(1600)) == 0)
        #expect(!timer.isDone(at: start.addingTimeInterval(1499.5)))
        #expect(timer.isDone(at: start.addingTimeInterval(1500)))
        #expect(timer.fraction(at: start) == 1)
        #expect(timer.fraction(at: start.addingTimeInterval(750)) == 0.5)
        #expect(timer.fraction(at: start.addingTimeInterval(9999)) == 0)
    }

    @Test func collapsedLabelIsWholeMinutesUntilTheLastOne() {
        let timer = Countdown(minutes: 25, from: start)
        func label(left seconds: TimeInterval) -> String {
            timer.shortLabel(at: timer.endsAt.addingTimeInterval(-seconds))
        }
        // Rounded up, so it never claims less time than is left, and it changes once a minute.
        #expect(label(left: 1500) == "25m")
        #expect(label(left: 1441) == "25m")
        #expect(label(left: 1440) == "24m")
        #expect(label(left: 61) == "2m")
        #expect(label(left: 60) == "1m")
        #expect(label(left: 59.2) == "1m")
        #expect(label(left: 59) == "59s")
        #expect(label(left: 0.4) == "1s")
        #expect(label(left: 0) == "0s")
        #expect(!timer.isLastMinute(at: timer.endsAt.addingTimeInterval(-60)))
        #expect(timer.isLastMinute(at: timer.endsAt.addingTimeInterval(-59)))
    }

    @Test func clockLabelShowsMinutesAndSeconds() {
        let timer = Countdown(minutes: 45, from: start)
        #expect(timer.clockLabel(at: start) == "45:00")
        // Rounded up like the short label, so the two never disagree.
        #expect(timer.clockLabel(at: start.addingTimeInterval(79.5)) == "43:41")
        #expect(timer.clockLabel(at: timer.endsAt.addingTimeInterval(-5)) == "0:05")
        #expect(timer.clockLabel(at: timer.endsAt.addingTimeInterval(5)) == "0:00")
    }

    @Test func finishingIsAPeekThatAlwaysShows() {
        let peek = Peek.timerDone
        #expect(peek.isCritical)
        #expect(peek.text == "Timer done")
        #expect(peek.announcement == "Timer finished")
        var arbiter = PeekArbiter()
        arbiter.offer(peek, at: 0, inputWaiting: true)
        #expect(arbiter.current == peek)
    }
}
