import ExactAppModules
import ExactModules
import Foundation

#if os(macOS)
  import AppKit
#endif

/// The port of docs/PROTOCOL.md section 4. `launch()` runs once, before the first window.
final class PortModule: ExactModule {
  override class var views: [String: ExactNativeFactory] {
    [Mark.tag: Mark.factory { _, events in Mark(events: events) }]
  }

  private static let ballastBytes = 200 * 1024 * 1024

  private let folders = LabFolders()
  private var screen = LaunchArguments.screens[0]
  private var failure = ""
  private var ballast: Data?

  func launch() {
    startDriverFiles()
    folders.shareImages()
    do {
      let arguments = try LaunchArguments(Array(CommandLine.arguments.dropFirst()))
      screen = arguments.goto ?? screen
      if arguments.reset { try folders.wipe() }
      if let control = arguments.control { start(control) }
    } catch let error as LaunchArguments.Invalid {
      failure = error.reason
    } catch {
      failure = "--lab-reset: \(error.localizedDescription)"
    }
  }

  func start(context: CallContext, args: LocalPort_StartArgs) async throws -> Launch {
    Launch(screen: screen, failure: failure)
  }

  func measure(context: CallContext, args: LocalPort_MeasureArgs) async throws -> String {
    #if os(macOS)
      let campaign = "owner-\(Int(Date.now.timeIntervalSince1970))"
      let measurement = try Measurement(
        home: folders.home, campaign: campaign, environment: ProcessInfo.processInfo.environment)
      try measurement.run(arm: "exact-mac")
      return campaign
    #else
      throw ModuleCallError.invalidArgument(field: "platform", detail: "The iPhone is measured from a Mac.")
    #endif
  }

  func quit(context: CallContext, args: LocalPort_QuitArgs) async throws -> String {
    #if os(macOS)
      NSApplication.shared.terminate(nil)
    #endif
    return ""
  }

  private func startDriverFiles() {
    #if os(iOS)
      DriverFile.signals?.restart()
      if let started = Clock.processStart() {
        DriverFile.signals?.append(["signpost": .name("exec"), "t": .decimal(started)])
      }
      Footprint.start()
    #endif
  }

  private func start(_ control: LaunchArguments.Control) {
    switch control {
    case .stall: FrameClock.shared.startStalls()
    case .ballast: ballast = Data(repeating: 0xA5, count: Self.ballastBytes)
    case .inputDelay: InputDelay.start()
    }
  }
}
