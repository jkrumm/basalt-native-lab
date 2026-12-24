import Testing

@testable import LabPhone

@MainActor
struct MotionTests {
    /// SH6: SwiftUI's `Animation` has no public getter for its parameters, so the test reads the constants the spring is built from.
    @Test func motionSpringParams() {
        #expect(Motion.selectionResponse == 0.35)
        #expect(Motion.selectionDamping == 0.85)
    }
}
