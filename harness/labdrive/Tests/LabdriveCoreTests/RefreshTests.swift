import Testing

@testable import LabdriveCore

private func mode(_ hz: Double, width: Int = 1512) -> Refresh.Mode {
    Refresh.Mode(width: width, height: 982, pixelWidth: width * 2, pixelHeight: 1964, hz: hz)
}

/// A panel set to 48 Hz is switched to the same picture at 120 Hz, never to another resolution.
@Test func aSlowPanelTakesTheSamePictureAt120() {
    #expect(!Refresh.allows(48))
    #expect(Refresh.allows(120))
    #expect(Refresh.pick(current: mode(48), from: [mode(120, width: 1800), mode(60), mode(120)]) == 2)
    #expect(Refresh.pick(current: mode(48), from: [mode(60), mode(120, width: 1800)]) == nil)
}

/// A guest has no 120 Hz mode, so the verbs that look go on without it; the ones that measure never do.
@Test func onlyTheVerbsThatLookGoOnInAGuest() {
    #expect(!Refresh.holds("run", guest: true))
    #expect(!Refresh.holds("snap", guest: true))
    #expect(Refresh.holds("campaign", guest: true))
    #expect(Refresh.holds("selftest", guest: true))
    #expect(Refresh.holds("run", guest: false))
    #expect(Refresh.holds("snap", guest: false))
}
