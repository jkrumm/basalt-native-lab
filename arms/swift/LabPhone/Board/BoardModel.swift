import Foundation
import LabCore
import LabKit
import Observation

/// The sheet of B4; one at a time, so the id never changes.
struct CardSearch: Identifiable {
    let id = 0
}

/// The board over the core: every change is one core operation (B7) with one inverse registered for Undo (B6), which the
/// shake gesture and the toolbar pair run. Copied from the Mac arm: each platform keeps its own.
@Observable
final class BoardModel {
    /// How many changes the core's history holds (`HISTORY_DEPTH`): the UndoManager offers no more.
    static let historyDepth = 100

    private(set) var columns: [Column] = []
    private(set) var cards: [UInt32: [Card]] = [:]
    var selection: UInt32?
    private(set) var editing: UInt32?
    var draft = ""
    /// The edit of `editing` is its estimate, not its title (C1).
    private(set) var editingEstimate = false
    var estimateDraft = ""
    /// The columns shown by estimate, highest first (C1).
    var sortedColumns: Set<UInt32> = []
    var search: CardSearch?
    /// The leading column of the page on show.
    var page: UInt32?
    /// What the toolbar pair can still step through.
    private(set) var undoSteps = 0
    private(set) var redoSteps = 0
    /// The card whose date control is open.
    var duePicking: UInt32?
    /// Keeps the pending notifications in step; setting it syncs them once.
    @ObservationIgnored var scheduler: DueScheduler? {
        didSet { remind() }
    }
    /// The card a column is asked to scroll to; the column clears it.
    var reveal: UInt32?
    /// The last core error, shown until it is dismissed.
    var failure: String?

    @ObservationIgnored let core: Core?
    @ObservationIgnored weak var undoManager: UndoManager? {
        didSet { undoManager?.levelsOfUndo = Self.historyDepth }
    }
    /// Wraps what an input does that reaches the board directly, as Undo and Redo do: the shell's `react`.
    @ObservationIgnored var react: (() -> Void) -> Void = { $0() }

    init(core: Core?) {
        self.core = core
        reload()
    }

    func reload() {
        guard let core else { return }
        attempt {
            columns = try core.columns()
            cards = try Dictionary(uniqueKeysWithValues: columns.map { try ($0.id, core.cards(columnId: $0.id)) })
        }
    }

    func card(_ id: UInt32?) -> Card? {
        guard let id else { return nil }
        for list in cards.values {
            if let card = list.first(where: { $0.id == id }) { return card }
        }
        return nil
    }

    var allCards: [Card] { columns.flatMap { cards[$0.id] ?? [] } }

    func toggleSort(_ column: UInt32) {
        sortedColumns.formSymmetricDifference([column])
    }

    /// A column's cards as shown: the core's order, or by estimate with ties and unestimated cards in that order.
    func ordered(_ column: UInt32) -> [Card] {
        let cards = cards[column] ?? []
        guard sortedColumns.contains(column) else { return cards }
        return cards.sorted {
            let (first, second) = (Int($0.estimate ?? 0), Int($1.estimate ?? 0))
            if $0.estimate != nil, $1.estimate != nil, first != second { return first > second }
            if ($0.estimate == nil) != ($1.estimate == nil) { return $0.estimate != nil }
            return $0.position < $1.position
        }
    }

    /// The columns a page holds: the next one stays in sight, so a card can be dragged to it.
    static let columnsPerPage = 2

    /// Pages to the page that holds `column`.
    func show(column: UInt32) {
        guard let index = columns.firstIndex(where: { $0.id == column }) else { return }
        page = columns[index - index % Self.columnsPerPage].id
    }

    func isOnPage(_ column: UInt32) -> Bool {
        let first = columns.firstIndex { $0.id == page } ?? 0
        guard let index = columns.firstIndex(where: { $0.id == column }) else { return false }
        return (first..<first + Self.columnsPerPage).contains(index)
    }

    // MARK: Changes

    func move(_ id: UInt32, to column: UInt32, at position: Int) {
        guard let card = card(id), let target = cards[column] else { return }
        let end = column == card.columnId ? target.count - 1 : target.count
        let position = max(0, min(position, end))
        guard column != card.columnId || position != Int(card.position) else { return }
        // A sorted column shows no order of its own, so a move within it would change only the hidden one.
        guard column != card.columnId || !sortedColumns.contains(column) else { return }
        change("Move Card") { try $0.moveCard(id: id, toColumn: column, toPosition: UInt32(position)) }
    }

    /// A card dropped on a card takes its place; dropped on a column it goes to the end.
    func drop(_ id: UInt32, on target: Card) {
        guard id != target.id else { return }
        move(id, to: target.columnId, at: Int(target.position))
        selection = id
    }

    func drop(_ id: UInt32, on column: Column) {
        move(id, to: column.id, at: cards[column.id]?.count ?? 0)
        selection = id
    }

    /// One step up or down, or to the neighbouring column at the same height.
    func moveSelection(columns step: Int, rows: Int) {
        guard let card = card(selection), let index = columns.firstIndex(where: { $0.id == card.columnId }) else {
            return
        }
        let column = columns[max(0, min(index + step, columns.count - 1))].id
        move(card.id, to: column, at: Int(card.position) + rows)
        if step != 0 { show(column: column) }
        reveal = card.id
    }

    func duplicate(_ id: UInt32) {
        change("Duplicate Card") { _ = try $0.duplicateCard(id: id) }
    }

    func delete(_ id: UInt32) {
        guard let card = card(id) else { return }
        if editing == id { cancelEdit() }
        let list = ordered(card.columnId)
        let next = list.drop { $0.id != id }.dropFirst().first ?? list.last { $0.id != id }
        change("Delete Card") { try $0.deleteCard(id: id) }
        if selection == id { selection = next?.id }
    }

    /// A tap selects; a tap on the selected card edits its title (B3).
    func tap(_ id: UInt32) {
        guard editing != id else { return }
        if selection == id {
            edit(id)
        } else {
            commitEdit()
            selection = id
        }
    }

    func edit(_ id: UInt32) {
        commitEdit()
        guard let card = card(id) else { return }
        selection = id
        draft = card.title
        editing = id
    }

    func editEstimate(_ id: UInt32) {
        commitEdit()
        guard let card = card(id) else { return }
        selection = id
        estimateDraft = card.estimate.map { String($0) } ?? ""
        editing = id
        editingEstimate = true
    }

    /// Saves the open title; an empty or unchanged one leaves the card as it is. An open estimate is saved instead.
    func commitEdit() {
        guard let id = editing else { return }
        editing = nil
        if editingEstimate {
            editingEstimate = false
            commitEstimate(id)
            return
        }
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let card = card(id), !title.isEmpty, title != card.title else { return }
        change("Rename Card") { try $0.renameCard(id: id, title: title) }
    }

    func cancelEdit() {
        editing = nil
        editingEstimate = false
    }

    /// A number is clamped to 0 to 13, an empty field clears the estimate, anything else leaves it.
    private func commitEstimate(_ id: UInt32) {
        let text = estimateDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = Int(text).map { UInt8(max(0, min($0, 13))) }
        guard let card = card(id), text.isEmpty || number != nil, number != card.estimate else { return }
        change("Set Estimate") { try $0.setCardEstimate(id: id, estimate: number) }
    }

    func open(_ id: UInt32) {
        commitEdit()
        selection = id
        if let card = card(id) { show(column: card.columnId) }
        reveal = id
    }

    /// Sets, changes or clears a card's due date; the first date set asks for notifications.
    func setDue(_ id: UInt32, to day: String?) {
        guard let card = card(id), card.due != day else { return }
        if day != nil { scheduler?.askPermission() }
        change(day == nil ? "Clear Due Date" : "Set Due Date") { try $0.setCardDue(id: id, due: day) }
    }

    private func remind() {
        scheduler?.sync(allCards)
    }

    // MARK: Actions

    /// Whether a card action is allowed for this card; `typing` covers the fields outside the board.
    func allows(_ action: CardAction, on id: UInt32?, onBoard: Bool = true, typing: Bool = false) -> Bool {
        action.isAllowed(
            in: CardActionContext(
                onBoard: onBoard, hasCard: card(id) != nil, typing: typing || editing != nil || duePicking != nil))
    }

    /// What every surface does when an action is chosen. `move` is the submenu, run by `move(_:toColumn:)`.
    func perform(_ action: CardAction, on id: UInt32) {
        switch action {
        case .rename: edit(id)
        case .setEstimate: editEstimate(id)
        case .setDue:
            guard card(id) != nil else { return }
            selection = id
            duePicking = id
        case .sort: card(id).map { toggleSort($0.columnId) }
        case .duplicate: duplicate(id)
        case .delete: delete(id)
        case .move: break
        case .moveUp: step(id, columns: 0, rows: -1)
        case .moveDown: step(id, columns: 0, rows: 1)
        case .moveLeft: step(id, columns: -1, rows: 0)
        case .moveRight: step(id, columns: 1, rows: 0)
        }
    }

    func move(_ id: UInt32, toColumn column: UInt32) {
        move(id, to: column, at: cards[column]?.count ?? 0)
    }

    private func step(_ id: UInt32, columns: Int, rows: Int) {
        selection = id
        moveSelection(columns: columns, rows: rows)
    }

    // MARK: Undo

    /// Runs one core change that adds one entry to the core's history, and registers its inverse.
    private func change(_ name: String, _ body: (Core) throws -> Void) {
        guard let core else { return }
        guard attempt({ try body(core) }) else { return }
        register(name, undoing: true)
        undoSteps = min(undoSteps + 1, Self.historyDepth)
        redoSteps = 0
        reload()
        remind()
    }

    private func register(_ name: String, undoing: Bool) {
        guard let undoManager else { return }
        undoManager.beginUndoGrouping()
        undoManager.registerUndo(withTarget: self) { board in
            MainActor.assumeIsolated { board.react { board.replay(name, undo: undoing) } }
        }
        undoManager.setActionName(name)
        undoManager.endUndoGrouping()
    }

    /// The inverse: the core's history holds what the change did, so undo and redo step through it.
    private func replay(_ name: String, undo: Bool) {
        guard let core else { return }
        cancelEdit()
        var stepped = false
        guard attempt({ stepped = try undo ? core.undo() : core.redo() }), stepped else {
            // The entry is spent and cannot be put back from inside an undo: drop the stack, so no menu item names a
            // step the core's history would not take.
            undoManager?.removeAllActions(withTarget: self)
            undoSteps = 0
            redoSteps = 0
            return
        }
        register(name, undoing: !undo)
        undoSteps += undo ? -1 : 1
        redoSteps += undo ? 1 : -1
        reload()
        remind()
    }

    @discardableResult
    private func attempt(_ body: () throws -> Void) -> Bool {
        do {
            try body()
            failure = nil
            return true
        } catch {
            failure = String(describing: error)
            return false
        }
    }
}
