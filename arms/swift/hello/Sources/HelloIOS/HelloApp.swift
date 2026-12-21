import Foundation
import SwiftUI

// Prints the core's string (read by `devicectl ... --console`), shows it, then exits after --lab-exit-after seconds (default 12)
// so a console launch returns by itself.
@main
struct HelloApp: App {
    private let message = hello(name: "iPhone")

    init() {
        print(message)
        fflush(stdout)
        let args = CommandLine.arguments
        let lifetime = args.firstIndex(of: "--lab-exit-after").flatMap { Double(args[safe: $0 + 1] ?? "") } ?? 12
        DispatchQueue.main.asyncAfter(deadline: .now() + lifetime) { exit(0) }
    }

    var body: some Scene {
        WindowGroup {
            Text(message).font(.title2).padding()
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
