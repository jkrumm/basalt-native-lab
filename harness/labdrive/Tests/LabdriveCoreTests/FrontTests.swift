import Testing

@testable import LabdriveCore

/// A run started from Terminal: Terminal stays active over the launch, so no arm comes forward.
@Test func aTerminalThatStartedTheRunLeavesTheFront() {
    #expect(Front.leaves(active: 10, activeBundleID: "com.apple.Terminal", starter: 10, launching: true))
    #expect(Front.leaves(active: 10, activeBundleID: "com.apple.Terminal", starter: 10, launching: false))
}

/// A window makes its app active before it is on screen: the first looks find no prompt yet.
@Test func aPromptThatShowsLateIsStillReported() {
    var time = 0.0, looks = 0
    let prompt = {
        looks += 1
        if looks == 3 { throw LabError.notRun("session: a System Settings window is open") }
    }
    #expect(throws: LabError.self) { try Front.awaitPrompt(prompt, ms: 200, now: { time }, pause: { time += 50 }) }
    #expect(looks == 3)
}

@Test func aPlainLossOfTheFrontEndsTheWait() throws {
    var time = 0.0, looks = 0
    try Front.awaitPrompt({ looks += 1 }, ms: 200, now: { time }, pause: { time += 50 })
    #expect(looks == 4)
}

@Test func theArmAndTheFinderStayInFront() {
    #expect(!Front.leaves(active: 20, activeBundleID: "arm", starter: 10, launching: false))
    #expect(!Front.leaves(active: 30, activeBundleID: Front.finder, starter: 30, launching: true))
    #expect(!Front.leaves(active: nil, activeBundleID: nil, starter: nil, launching: true))
}
