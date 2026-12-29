import Testing
@testable import LabdriveCore

struct GridTests {
    /// BGRA words of a grid: `painted` of a hundred pixels hold a picture, the rest the background.
    private func pixels(_ painted: Int) -> [UInt32] {
        (0..<100).map { $0 < painted ? UInt32(0x00_40_80 + $0 * 0x03_03_03) : 0x2C_2C_2E }
    }

    @Test func aBlankGridIsNotShownAndAFullOneIs() {
        #expect(Frames.offColourShare(pixels(0)) < Frames.gridShown)
        #expect(Frames.offColourShare(pixels(93)) >= Frames.gridShown)
    }

    @Test func gapsBetweenPlaceholdersAreNoThumbnails() {
        #expect(Frames.offColourShare(pixels(6)) < Frames.gridShown)
    }

    @Test func aColourCloseToTheBackgroundIsTheBackground() {
        #expect(Frames.offColourShare([UInt32](repeating: 0x2C_2C_2E, count: 9) + [0x2E_2E_30]) == 0)
    }
}
