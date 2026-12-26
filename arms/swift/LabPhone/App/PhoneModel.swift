import LabKit
import Observation
import SwiftUI

/// The shell's state and the port: what the harness asked for, the open core and the screen on show.
@Observable
final class PhoneModel {
    var screen: LabScreen
    var searchText = ""
    private(set) var library: LabLibrary?
    private(set) var failure: String?

    /// The board's state outlives its screen, and its undo history with it.
    private(set) var board = BoardModel(core: nil)

    /// The photo a step in the viewer waits for.
    @ObservationIgnored private(set) var awaitedPhoto: String?
    @ObservationIgnored let port: LabPort
    /// T1 to T5, applied at the root.
    let theme: ThemeSettings
    @ObservationIgnored let clock = PresentationClock()
    @ObservationIgnored private let footprint = Footprint.sample()

    init(reminders: (any ReminderCenter)? = nil) {
        Stamps.start()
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
                    paths: .phone(arm: "swift-ios"), port: port,
                    manifest: resources.appending(path: "manifest.json"),
                    reader: resources.appending(path: "reader"))
            } catch {
                failure = String(describing: error)
            }
            board = BoardModel(core: library?.core)
            // The cards are read here only: an arm that cannot read them has not opened, and posts no `lab.ready`.
            failure = failure ?? board.failure
            board.react = { [weak self] reaction in self?.react(reaction) }
            if let reminders { board.scheduler = DueScheduler(center: reminders) }
            if port.control == .stall, let core = library?.core {
                clock.everyFrame = { if core.stallTick() { Signposts.stall() } }
            }
        #endif
    }

    /// The reaction to an input: held back by the input-delay control, then signposted on the frame that shows it.
    func react(_ reaction: () -> Void) {
        if port.control == .inputDelay { _ = library?.core.inputDelay() }
        reaction()
        clock.afterNextFrame { Signposts.presented() }
    }

    /// A step in the viewer to `photo`: it shows once that photo's image is set, not on this frame.
    func step(to photo: String, _ reaction: () -> Void) {
        if port.control == .inputDelay { _ = library?.core.inputDelay() }
        reaction()
        awaitedPhoto = photo
    }

    /// The viewer's current page holds its image.
    func photoShown(_ id: String) {
        guard awaitedPhoto == id else { return }
        awaitedPhoto = nil
        clock.afterNextFrame { Signposts.presented() }
    }

    /// `lab.ready` for the screen on show, on the frame that holds its content, with the footprint beside it.
    func screenAppeared(_ screen: LabScreen) {
        // A failed open shows no content: no signal, so the harness counts the run as failed.
        guard failure == nil else { return }
        clock.afterNextFrame {
            Signposts.ready(screen)
            do {
                try Footprint.append()
            } catch {
                FileHandle.standardError.write(Data("lab: footprint: \(error)\n".utf8))
            }
        }
    }

    /// A row of "Due": the board, with the card selected and in view.
    func showOnBoard(_ id: UInt32) {
        react {
            searchText = ""
            screen = .board
            board.open(id)
        }
    }

    /// A chosen notification.
    func openDue() {
        react {
            board.duePicking = nil
            board.search = nil
            screen = .due
        }
    }

    func toggleScheme(from shown: ColorScheme) {
        react { theme.scheme = shown == .dark ? .light : .dark }
    }
}
