import CoreGraphics
import Foundation
import Testing
@testable import TinyCrewCore

@Suite struct NotchGeometryTests {
    // The 14-inch MacBook Pro: 1512 x 982 pt, 32 pt safe area, 663.5 pt on each side.
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test func notchOnA14InchMacBookPro() throws {
        let notch = try #require(NotchGeometry.notchRect(screenFrame: screen, safeAreaTop: 32,
                                                         leftAreaWidth: 663.5, rightAreaWidth: 663.5))
        #expect(notch == CGRect(x: 663.5, y: 950, width: 185, height: 32))
    }

    @Test func screenOffsetInAMultiDisplayLayout() throws {
        let offset = CGRect(x: -1512, y: 200, width: 1512, height: 982)
        let notch = try #require(NotchGeometry.notchRect(screenFrame: offset, safeAreaTop: 32,
                                                         leftAreaWidth: 663.5, rightAreaWidth: 663.5))
        #expect(notch.origin == CGPoint(x: -848.5, y: 1150))
    }

    @Test func noNotchWithoutASafeArea() {
        #expect(NotchGeometry.notchRect(screenFrame: screen, safeAreaTop: 0,
                                        leftAreaWidth: 0, rightAreaWidth: 0) == nil)
        // An external display reports no side strips either.
        #expect(NotchGeometry.notchRect(screenFrame: screen, safeAreaTop: 0,
                                        leftAreaWidth: 756, rightAreaWidth: 756) == nil)
    }

    /// Otherwise the whole width of the screen would count as the notch.
    @Test func noNotchWithoutRoomOnBothSides() {
        for (left, right) in [(0, 0), (663.5, 0), (0, 663.5)] as [(CGFloat, CGFloat)] {
            #expect(NotchGeometry.notchRect(screenFrame: screen, safeAreaTop: 32,
                                            leftAreaWidth: left, rightAreaWidth: right) == nil)
        }
    }
}
