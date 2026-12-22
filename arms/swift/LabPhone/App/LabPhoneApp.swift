import LabKit
import SwiftUI

/// Stub: the iPhone shell row builds the four tabs.
@main
struct LabPhoneApp: App {
    var body: some Scene {
        WindowGroup {
            #if HELLO
                Color.clear
            #else
                ContentUnavailableView("Basalt Lab", systemImage: LabScreen.photos.symbol)
            #endif
        }
    }
}
