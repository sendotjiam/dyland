import Testing
@testable import DylandCore

@Test func versionIsSet() {
    #expect(!DylandCore.version.isEmpty)
}
