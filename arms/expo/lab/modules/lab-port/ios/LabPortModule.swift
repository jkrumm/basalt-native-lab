import ExpoModulesCore
import Foundation
import os

public class LabPortModule: Module {
    public func definition() -> ModuleDefinition {
        Name("LabPort")

        Events("onShake", "onSearchKey")

        OnCreate {
            Keys.send = { [weak self] event in self?.sendEvent(event) }
        }

        Function("log") { (message: String) in
            Logger(subsystem: "com.jkrumm.basaltlab", category: "app").notice("\(message, privacy: .public)")
            fputs(message + "\n", stderr)
        }

        Function("listenKeys") {
            DispatchQueue.main.async { Keys.listen() }
        }

        Function("arguments") { Array(CommandLine.arguments.dropFirst()) }

        Function("prepare") { (reset: Bool) -> [String: String] in
            let paths = try Paths.prepare(reset: reset)
            Thumbs.shared.use(paths)
            return paths
        }

        Function("ready") { (screen: String) in
            DispatchQueue.main.async { Clock.shared.afterNextFrame { Signposts.ready(screen) } }
        }

        Function("presented") {
            DispatchQueue.main.async { Clock.shared.afterNextFrame { Signposts.presented() } }
        }

        Function("typing") { (delayed: Bool) in
            DispatchQueue.main.async { Typing.observe(delayed: delayed) }
        }

        AsyncFunction("thumbPath") { (id: String, pixelSize: Int, promise: Promise) in
            Thumbs.shared.queue.async {
                do {
                    promise.resolve(try Thumbs.shared.path(id: id, pixelSize: pixelSize))
                } catch {
                    promise.reject("ERR_THUMB", "\(id): \(error)")
                }
            }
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
