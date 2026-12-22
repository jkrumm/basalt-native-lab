import SwiftUI

@main
struct LabPhoneApp: App {
    @State private var model = PhoneModel()

    var body: some Scene {
        WindowGroup {
            Shell(model: model)
                .runsTestTools(model)
        }
    }
}
