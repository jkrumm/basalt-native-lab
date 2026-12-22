import AppKit
import LabKit
import Observation

/// The shell's state and the port: what the harness asked for, the open core and the screen on show.
@Observable
final class AppModel {
    var screen: LabScreen
    var searchText = ""
    let theme: ThemeSettings
    /// Counts the requests to focus the search field (Cmd-F).
    private(set) var searchRequests = 0
    /// Counts Find Next and Find Previous (Cmd-G, Cmd-Shift-G), which the Reader answers.
    private(set) var findNextRequests = 0
    private(set) var findPreviousRequests = 0
    private(set) var library: LabLibrary?
    private(set) var failure: String?

    @ObservationIgnored let port: LabPort
    @ObservationIgnored let clock = PresentationClock()
    @ObservationIgnored private let paths = LabPaths(arm: "swift-mac")

    init() {
        do {
            port = try LabPort(arguments: Array(CommandLine.arguments.dropFirst()))
        } catch {
            FileHandle.standardError.write(Data("lab: \(error)\n".utf8))
            exit(2)
        }
        screen = port.goto ?? .photos
        theme = ThemeSettings(reset: port.reset)
        // The hello twin is the floor: the shell with nothing behind it.
        #if !HELLO
            do {
                guard let resources = Bundle.main.resourceURL else { return }
                library = try LabLibrary.open(
                    paths: paths, port: port, manifest: resources.appending(path: "manifest.json"),
                    reader: resources.appending(path: "reader"))
            } catch {
                failure = String(describing: error)
            }
            if port.control == .stall, let core = library?.core {
                clock.everyFrame = { _ = core.stallTick() }
            }
        #endif
    }

    /// The reaction to an input: held back by the input-delay control, then signposted on the frame that shows it.
    func react(_ reaction: () -> Void) {
        if port.control == .inputDelay { _ = library?.core.inputDelay() }
        reaction()
        clock.afterNextFrame { Signposts.presented() }
    }

    /// `lab.ready` for the screen on show, on the frame that holds its content.
    func screenAppeared(_ screen: LabScreen) {
        // A failed open shows no content: no signal, so the harness counts the run as failed.
        guard failure == nil else { return }
        clock.afterNextFrame { Signposts.ready(screen) }
    }

    func perform(_ action: LabAction) {
        switch action {
        case .photos: react { screen = .photos }
        case .board: react { screen = .board }
        case .reader: react { screen = .reader }
        case .theme: react { screen = .theme }
        case .find: react { searchRequests += 1 }
        case .findNext: findNextRequests += 1
        case .findPrevious: findPreviousRequests += 1
        case .toggleScheme: react { theme.toggleScheme() }
        case .cycleContrast: react { theme.cycleContrast() }
        case .nextAccent: react { theme.nextAccent() }
        case .toggleGlass: react { theme.toggleGlass() }
        case .cycleDensity: react { theme.cycleDensity() }
        case .showWindow: break  // the views open the window: only they hold `openWindow`
        case .runMeasurement: runMeasurement()
        case .quit: NSApp.terminate(nil)
        }
    }

    private func runMeasurement() {
        guard let file = Bundle.main.url(forResource: "arm", withExtension: "toml"),
            let text = try? String(contentsOf: file, encoding: .utf8), let runner = Runner(armFile: text)
        else { return }
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
        let campaign = "owner-" + stamp.filter { $0.isNumber }
        let environment = ProcessInfo.processInfo.environment
        let (program, arguments) = runner.command(home: paths.home, campaign: campaign, environment: environment)
        let process = Process()
        process.executableURL = program
        process.arguments = arguments
        process.environment = environment.merging(["LAB_ARM": "swift-mac"]) { _, new in new }
        do {
            try process.run()
        } catch {
            FileHandle.standardError.write(Data("lab: runner \(program.path): \(error)\n".utf8))
        }
    }
}
