import Testing
@testable import TinyCrewCore

@Test func versionIsSet() {
    #expect(!TinyCrewCore.version.isEmpty)
}
