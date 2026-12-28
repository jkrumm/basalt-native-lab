import CoreGraphics
import Testing

@testable import LabdriveCore

private let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
private let arm = ScreenWindow(id: 1, pid: 100, owner: "arm", layer: 0, alpha: 1, bounds: CGRect(x: 100, y: 100, width: 800, height: 600))

private func window(id: UInt32, pid: Int32 = 200, owner: String = "app", layer: Int = 0, alpha: Double = 1, _ bounds: CGRect) -> ScreenWindow {
    ScreenWindow(id: id, pid: pid, owner: owner, layer: layer, alpha: alpha, bounds: bounds)
}

private let inside = CGRect(x: 300, y: 300, width: 100, height: 100)
private let outside = CGRect(x: 1000, y: 100, width: 200, height: 200)

private func covered(_ front: [ScreenWindow]) -> UInt32? {
    Cover.over(arm, in: front, ownPID: 1, display: display)?.id
}

@Test func aWindowInFrontOfTheArmCoversIt() {
    #expect(covered([arm, window(id: 2, inside)]) == nil)
    #expect(covered([window(id: 2, inside), arm]) == 2)
}

@Test func theMenuBarOrABannerCoversTheArmWhicheverItsPlaceInTheList() {
    let menuBar = window(id: 3, pid: 300, layer: 24, CGRect(x: 0, y: 0, width: 1920, height: 30))
    let banner = window(id: 4, pid: 400, layer: 25, CGRect(x: 100, y: 90, width: 800, height: 40))
    #expect(covered([arm, banner]) == 4)
    #expect(covered([menuBar, arm]) == nil)
}

@Test func onlyAWindowThatOverlapsTheFrameCovers() {
    #expect(covered([window(id: 2, outside), arm]) == nil)
}

@Test func theBackdropAndAnInvisibleWindowDoNotCover() {
    #expect(covered([window(id: 2, pid: 1, inside), arm]) == nil)
    #expect(covered([window(id: 2, alpha: 0, inside), arm]) == nil)
}

@Test func theDocksOverlayOfTheWholeDisplayCoversNothing() {
    let overlay = window(id: 5, pid: 500, owner: "com.apple.dock", layer: 20, display)
    let bar = window(id: 6, pid: 500, owner: "com.apple.dock", layer: 20, CGRect(x: 0, y: 650, width: 1920, height: 80))
    #expect(covered([overlay, arm]) == nil)
    #expect(covered([bar, arm]) == 6)
}

@Test func anArmNotOnScreenHasNoCover() {
    #expect(covered([window(id: 2, inside)]) == nil)
}

@Test func theNeutralIsLightForLightAndDarkForDark() throws {
    #expect(try #require(Neutral.gray(scheme: "light")) > 0.75)
    #expect(try #require(Neutral.gray(scheme: "dark")) < 0.25)
    #expect(Neutral.gray(scheme: "sepia") == nil)
}
