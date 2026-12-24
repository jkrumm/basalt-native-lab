import ExpoModulesCore
import Foundation

public class LabPortModule: Module {
    public func definition() -> ModuleDefinition {
        Name("LabPort")

        Events("onShake", "onSearchKey")

        OnCreate {
            Keys.send = { [weak self] event in self?.sendEvent(event) }
        }

        Function("listenKeys") {
            DispatchQueue.main.async { Keys.listen() }
        }

        Function("arguments") { Array(CommandLine.arguments.dropFirst()) }

        Function("prepare") { (reset: Bool) -> [String: String] in
            try Paths.prepare(reset: reset)
        }

        Function("ready") { (screen: String) in
            DispatchQueue.main.async { Clock.shared.afterNextFrame { Signposts.ready(screen) } }
        }

        Function("presented") {
            DispatchQueue.main.async { Clock.shared.afterNextFrame { Signposts.presented() } }
        }

        Function("stall") {
            DispatchQueue.main.async { Clock.shared.stall() }
        }
    }
}

/// Starts the two files at launch, before any JavaScript runs.
public class LabPortLaunch: ExpoAppDelegateSubscriber {
    private var footprint: (any DispatchSourceTimer)?

    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Stamps.start()
        footprint = Footprint.sample()
        return true
    }
}
