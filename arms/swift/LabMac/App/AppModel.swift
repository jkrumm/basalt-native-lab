import AppKit
import LabKit
import Observation

/// The shell's state and the port: what the harness asked for, the open core and the screen on show.
@Observable
final class AppModel {
    var screen: LabScreen
    var searchText = ""
    let theme: ThemeSettings
    /// Whether the toolbar's search field has the keyboard.
    var searching = false
    /// Counts the requests to focus the search field (Cmd-F).
    private(set) var searchRequests = 0
    /// Counts Find Next and Find Previous (Cmd-G, Cmd-Shift-G), which the Reader answers.
    private(set) var findNextRequests = 0
    private(set) var findPreviousRequests = 0
    private(set) var library: LabLibrary?
    private(set) var failure: String?

    /// The board's state outlives its screen: the menus act on its selection.
    private(set) var board = BoardModel(core: nil)

    let photos = PhotosModel()

    /// The photo a step in the viewer waits for.
    @ObservationIgnored private(set) var awaitedPhoto: String?
    @ObservationIgnored let port: LabPort
    @ObservationIgnored let clock = PresentationClock()
    @ObservationIgnored private let paths: LabPaths

    /// Opens the main window when the app has none; the views hand it over, only they hold `openWindow`.
    @ObservationIgnored var openMainWindow: () -> Void = {}

    init(paths: LabPaths = LabPaths(arm: "swift-mac"), reminders: (any ReminderCenter)? = nil) {
        self.paths = paths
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
        let stepsFrom = photos.viewing ? photos.current : nil
        reaction()
        // A step in the viewer shows once the new photo is set, not on this frame.
        if let stepsFrom, screen == .photos, photos.viewing, let current = photos.current, current != stepsFrom {
            awaitedPhoto = current
            return
        }
        clock.afterNextFrame { Signposts.presented() }
    }

    /// The viewer has set this photo's image.
    func photoShown(_ id: String) {
        guard awaitedPhoto == id else { return }
        awaitedPhoto = nil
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
        case .due: react { screen = .due }
        case .openPhoto: react { photos.open() }
        case .closePhoto: react { photos.close() }
        case .previousPhoto: react { photos.step(-1) }
        case .nextPhoto: react { photos.step(1) }
        case .actualSize: react { photos.toggleActualSize() }
        case .photoInfo: react { photos.showsInfo.toggle() }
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
        case .quit:
            board.commitEdit()
            NSApp.terminate(nil)
        case .palette:
            react {
                board.commitEdit()
                screen = .board
                board.paletteOpen.toggle()
            }
        case .editCard, .editEstimate, .setDue, .sortByEstimate, .duplicateCard, .deleteCard, .moveCardUp,
            .moveCardDown, .moveCardLeft, .moveCardRight:
            guard let cardAction = action.cardAction, let id = board.selection else { return }
            react { board.perform(cardAction, on: id) }
        }
    }

    /// Whether the action has what it acts on; a card action asks its declaration.
    func isAvailable(_ action: LabAction) -> Bool {
        if let cardAction = action.cardAction { return allows(cardAction) }
        if action.isForPhotos && (screen != .photos || searching) { return false }
        if [.closePhoto, .actualSize].contains(action) && !photos.viewing { return false }
        return true
    }

    /// The card action on the selected card.
    func allows(_ action: CardAction) -> Bool {
        board.allows(action, on: board.selection, onBoard: screen == .board, typing: searching)
    }

    /// The menu's state: the open palette keeps the card shortcuts for its own field, but still lists the actions.
    func isEnabled(_ action: LabAction) -> Bool {
        isAvailable(action) && !(action.cardAction != nil && board.paletteOpen)
    }

    func canMoveSelectedCard(to column: UInt32) -> Bool {
        allows(.move) && !board.paletteOpen && board.card(board.selection)?.columnId != column
    }

    func moveSelectedCard(to column: UInt32) {
        guard let id = board.selection else { return }
        react { board.move(id, toColumn: column) }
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
        openMainWindow()
        NSApp.activate()
        react {
            board.duePicking = nil
            screen = .due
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
