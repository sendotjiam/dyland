import CoreGraphics
import Foundation
import Testing
@testable import TinyCrewCore

struct CrewPosesTests {
    private static let states: [SessionState] = [.needsInput, .working, .live, .idle]

    private func pixels(_ agent: AgentKind, _ state: SessionState, _ frame: Int = 0) throws -> Data {
        let image = try #require(CrewPoses.image(agent: agent, state: state, frame: frame))
        #expect(image.width == 52 && image.height == 52)
        return try #require(image.dataProvider?.data) as Data
    }

    @Test(arguments: states) func everyAgentLooksDifferent(state: SessionState) throws {
        let looks = try Set(AgentKind.allCases.map { try pixels($0, state) })
        #expect(looks.count == AgentKind.allCases.count)
    }

    @Test(arguments: AgentKind.allCases) func everyStateLooksDifferent(agent: AgentKind) throws {
        #expect(try Set(Self.states.map { try pixels(agent, $0) }).count == Self.states.count)
    }

    @Test func movesUnlessLiveAndLoops() throws {
        for state in Self.states {
            let count = CrewPoses.frameCount(state)
            let frames = try Set((0..<count).map { try pixels(.codex, state, $0) })
            #expect((frames.count > 1) == (state != .live))
            #expect(try pixels(.codex, state, count) == pixels(.codex, state, 0))
        }
    }

    @Test func originNamesTheAgentOnce() {
        var session = AgentSession(id: "a", agent: .claudeCode, state: .idle, repo: "atlas", branch: "main")
        #expect(session.originLabel == "· Claude")
        session.orcaSessionID = "x"
        #expect(session.originLabel == "· Claude · Orca")
        session.branch = nil                      // the second line now reads "Claude Code"
        #expect(session.originLabel == "· Orca")
        session.orcaSessionID = nil
        #expect(session.originLabel == nil)
    }
}
