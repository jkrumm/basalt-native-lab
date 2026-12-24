import SwiftUI

/// SH6: the one spring of the iPhone app's selection and navigation changes. The values are the SPEC's (response 0.35 s,
/// damping fraction 0.85); a view takes `Motion.selection`, never a spring of its own.
enum Motion {
    static let selectionResponse: Double = 0.35
    static let selectionDamping: Double = 0.85
    static let selection = Animation.spring(response: selectionResponse, dampingFraction: selectionDamping)
}
