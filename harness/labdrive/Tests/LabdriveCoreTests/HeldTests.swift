import Testing

@testable import LabdriveCore

/// A campaign outlives the administrator right: what was opened while it held serves every later run.
@Test func whatWasOpenedServesAfterOpeningIsRefused() throws {
    var administrator = true
    let held = Held<Int>(open: {
        guard administrator else { throw LabError.notRun("refused") }
        return 1
    }, alive: { _ in true })
    #expect(try held.get() == 1)
    administrator = false
    #expect(try held.get() == 1)
}

@Test func aDeadOneIsOpenedAgain() throws {
    var opened = 0, alive = true
    let held = Held<Int>(open: { opened += 1; return opened }, alive: { _ in alive })
    #expect(try held.get() == 1)
    alive = false
    #expect(try held.get() == 2)
}
