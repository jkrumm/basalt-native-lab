internal import Foundation
internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridLabPort: HybridLabPortSpec {
  /// The two result files start with the module, once a process.
  private static let footprint: any DispatchSourceTimer = {
    Stamps.start()
    return Footprint.sample()
  }()
  private var ballast: Data?

  override init() throws {
    try super.init()
    _ = Self.footprint
  }

  func launchArguments() throws -> [String] {
    Array(CommandLine.arguments.dropFirst())
  }

  func prepare(reset: Bool) throws -> LabPaths {
    try Paths.prepare(reset: reset)
  }

  func ready(screen: String) throws {
    Clock.shared.afterNextFrame { Signposts.ready(screen) }
  }

  func readyWithImages(screen: String, count: Double) throws {
    ReadyImages.post(screen, count: Int(count))
  }

  func displayScale() throws -> Double {
    Double(Header.window?.traitCollection.displayScale ?? UITraitCollection.current.displayScale)
  }

  func button(leading: Bool, title: String, symbol: String, label: String, onPress: any Callback<(), Void>) throws {
    Header.button(leading: leading, title: title, symbol: symbol, label: label) {
      Self.report { try onPress.callSync(()) }
    }
  }

  func presented() throws {
    Clock.shared.afterNextFrame { Signposts.presented() }
  }

  func twinBallast() throws {
    ballast = Data(repeating: 0xA5, count: 200 * 1024 * 1024)
  }

  func header(
    onSearch: any Callback<String, Void>, onScheme: any Callback<(), Void>, onContents: (any Callback<(), Void>)?
  ) throws {
    Header.install(
      onSearch: { text in Self.report { try onSearch.callSync(text) } },
      onScheme: { Self.report { try onScheme.callSync(()) } },
      onContents: onContents.map { callback in { Self.report { try callback.callSync(()) } } })
  }

  func solidBars(color: Double?) throws {
    Bars.solid(try color.map { try UIColor(rgba: $0) })
  }

  func increasedContrast() throws -> Bool {
    UIAccessibility.isDarkerSystemColorsEnabled
  }

  func watchContrast(onChange: any Callback<Bool, Void>) throws {
    NotificationCenter.default.addObserver(
      forName: UIAccessibility.darkerSystemColorsStatusDidChangeNotification, object: nil, queue: .main
    ) { _ in Self.report { try onChange.callSync(UIAccessibility.isDarkerSystemColorsEnabled) } }
  }

  func boardBar(
    onUndo: any Callback<(), Void>, onRedo: any Callback<(), Void>, onSearch: any Callback<(), Void>
  ) throws {
    BoardBar.install(
      onUndo: { Self.report { try onUndo.callSync(()) } },
      onRedo: { Self.report { try onRedo.callSync(()) } },
      onSearch: { Self.report { try onSearch.callSync(()) } })
  }

  private static func report(_ call: () throws -> Void) {
    do {
      try call()
    } catch {
      FileHandle.standardError.write(Data("lab: port: \(error)\n".utf8))
    }
  }
}
