import CoreGraphics
import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct IslandLayoutTests {
    let notch = CGSize(width: 185, height: 32)
    let notchOnScreen = CGRect(x: 663.5, y: 950, width: 185, height: 32)

    @Test func collapsedPill() {
        let withSessions = IslandLayout.collapsed(notch: notch, rightEarShown: true)
        #expect(withSessions == CGRect(x: -36, y: 0, width: 265, height: 32))
        #expect(IslandLayout.screenFrame(withSessions, notch: notchOnScreen)
                == CGRect(x: 627.5, y: 950, width: 265, height: 32))
        #expect(IslandLayout.collapsed(notch: notch, rightEarShown: false).width == 221)
    }

    @Test func listShowsFiveRowsThenHalfOfTheSixth() {
        #expect(IslandLayout.listViewport(count: 0) == 0)
        #expect(IslandLayout.listViewport(count: 1) == 42)
        #expect(IslandLayout.listViewport(count: 5) == 218)
        #expect(IslandLayout.listViewport(count: 6) == 239)
        #expect(IslandLayout.listViewport(count: 40) == 239)
    }

    @Test func expandedCardIsCentredOnTheNotch() {
        let card = IslandLayout.expanded(notch: notch, sessionCount: 3)
        #expect(card == CGRect(x: -91.5, y: 0, width: 368, height: 32 + 4 + 130 + 6))
        #expect(card.midX == notch.width / 2)
        #expect(IslandLayout.expanded(notch: notch, sessionCount: 0, footer: 36).height == 70)

        let onScreen = IslandLayout.screenFrame(card, notch: notchOnScreen)
        #expect(onScreen.maxY == 982)
        #expect(onScreen.midX == 756)
    }

    @Test func panelLeavesRoomForTheShadow() {
        let card = IslandLayout.expanded(notch: notch, sessionCount: 1)
        let panel = IslandLayout.panel(forCard: card)
        #expect(panel.minY == 0)
        #expect(panel.contains(card.insetBy(dx: -IslandLayout.hoverMargin, dy: 0)))
        #expect(panel.maxY >= card.maxY + IslandLayout.hoverMargin)
    }
}

@Suite struct SessionPresentationTests {
    let now = Date(timeIntervalSince1970: 100_000)

    @Test func elapsedUsesCoarseBuckets() {
        func elapsed(_ seconds: TimeInterval) -> String {
            SessionPresentation.elapsed(since: now.addingTimeInterval(-seconds), now: now)
        }
        #expect(elapsed(0) == "<1m")
        #expect(elapsed(59) == "<1m")
        #expect(elapsed(60) == "1m")
        #expect(elapsed(14 * 60 + 30) == "14m")
        #expect(elapsed(2 * 3600 + 5 * 60) == "2h 05m")
        #expect(elapsed(-30) == "<1m")
        #expect(SessionPresentation.elapsed(since: nil, now: now) == "")
    }

    @Test func summaryNamesTheMostUrgentThing() {
        let idle = session("a", .claudeCode, .idle)
        let working = session("b", .claudeCode, .working)
        let waiting = session("c", .codex, .needsInput)
        #expect(SessionPresentation.summary([]) == "No sessions")
        #expect(SessionPresentation.summary([idle, idle]) == "2 active")
        #expect(SessionPresentation.summary([idle, working]) == "1 working")
        #expect(SessionPresentation.summary([idle, working, waiting]) == "1 needs input")
        #expect(SessionPresentation.summary([waiting, waiting]) == "2 need input")
        #expect(SessionPresentation.rollup([idle, working]) == .working)
        #expect(SessionPresentation.rollup([]) == nil)
        #expect(SessionPresentation.countLabel(9) == "9")
        #expect(SessionPresentation.countLabel(10) == "9+")
    }

    @Test func rowText() {
        var row = AgentSession(id: "x", agent: .claudeCode, state: .working, title: "Fix login bug")
        #expect(row.primaryText == "Fix login bug")
        #expect(row.secondaryText == "Claude Code")
        #expect(row.accessibilityLabel == "Claude Code, Fix login bug, Working")

        row.repo = "alpha"
        row.branch = "feat/rail-data"
        #expect(row.primaryText == "alpha")
        #expect(row.secondaryText == "feat/rail-data")
        #expect(row.secondaryIsBranch)

        row.worktreeName = "rail-data"
        #expect(row.secondaryText == "rail-data")
        #expect(!row.secondaryIsBranch)
        #expect(row.accessibilityLabel == "Claude Code, alpha, rail-data, Working")

        #expect(row.workLabels.isEmpty)
        row.changed = 3
        #expect(row.workLabels == ["3 changed"])
        row.ahead = 0
        #expect(row.workLabels == ["3 changed"])
        row.ahead = 2
        row.changed = 140
        #expect(row.workLabels == ["99+ changed", "2 ahead"])
        #expect(row.accessibilityLabel == "Claude Code, alpha, rail-data, 99+ changed, 2 ahead, Working")
    }
}
