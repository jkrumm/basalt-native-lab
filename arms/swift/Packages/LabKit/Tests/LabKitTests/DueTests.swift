import Foundation
import LabCore
import Testing

@testable import LabKit

private func card(_ id: UInt32, _ due: String?, title: String = "Card") -> Card {
    Card(
        id: id, columnId: 1, position: id, title: title, body: "", label: "feature", created: 0, estimate: nil, due: due
    )
}

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}

private func at(_ hour: Int, _ minute: Int = 0) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: hour, minute: minute))!
}

struct DueGroupTests {
    @Test(arguments: [
        ("2026-12-25", DueGroup.overdue), ("2026-12-26", .today), ("2026-12-27", .nextSevenDays),
        ("2027-01-02", .nextSevenDays), ("2027-01-03", .later),
    ])
    func boundaries(day: String, group: DueGroup) {
        #expect(DueGroup.of(day, today: "2026-12-26") == group)
    }

    @Test func ordersByDateThenTitleAndLeavesEmptyGroupsOut() {
        let cards = [
            card(1, "2027-02-01", title: "b"), card(2, "2026-12-01"), card(3, "2027-02-01", title: "a"),
            card(4, nil), card(5, "2027-01-09"),
        ]
        let sections = DueGroup.sections(cards, today: "2026-12-26")
        #expect(sections.map(\.id) == [.overdue, .later])
        #expect(sections.map { $0.cards.map(\.id) } == [[2], [5, 3, 1]])
        #expect(DueGroup.sections([card(4, nil)], today: "2026-12-26").isEmpty)
    }
}

struct DueReminderTests {
    private let cards = [card(1, "2026-12-25"), card(2, "2026-12-26"), card(3, "2026-12-27"), card(4, nil)]

    @Test func oneForEveryCardWhoseNineOClockIsAhead() {
        #expect(DueReminder.planned(for: cards, now: at(8, 59), calendar: utc).map(\.cardID) == [2, 3])
        #expect(DueReminder.planned(for: cards, now: at(9), calendar: utc).map(\.cardID) == [3])
        let components = DueReminder.planned(for: cards, now: at(8), calendar: utc).first?.fireComponents
        #expect(components == DateComponents(year: 2026, month: 12, day: 26, hour: 9, minute: 0))
    }

    @Test func theEarliestDaysFillTheSystemsLimit() {
        let many = (1...UInt32(80)).map { card($0, DueDay.adding(Int(81 - $0), to: "2026-12-26")) }
        let planned = DueReminder.planned(for: many, now: at(8), calendar: utc)
        #expect(planned.count == DueReminder.limit)
        #expect(planned.first?.cardID == 80)
        #expect(planned.last?.cardID == 17)
    }

    @Test func aDayStaysADayThroughTheDateControl() throws {
        let date = try #require(DueDay.date("2027-03-28"))
        #expect(DueDay.string(date) == "2027-03-28")
    }
}

struct CardActionTests {
    @Test func allowedNeedsACardOnTheBoardAndAFreeKeyboard() {
        for action in CardAction.allCases {
            #expect(action.isAllowed(in: CardActionContext(onBoard: true, hasCard: true, typing: false)))
            #expect(!action.isAllowed(in: CardActionContext(onBoard: false, hasCard: true, typing: false)))
            #expect(!action.isAllowed(in: CardActionContext(onBoard: true, hasCard: false, typing: false)))
            #expect(!action.isAllowed(in: CardActionContext(onBoard: true, hasCard: true, typing: true)))
        }
    }

    @Test func everyActionButMoveHasAShortcutOfItsOwn() {
        #expect(CardAction.allCases.filter { $0.shortcut == nil } == [.move])
        let shortcuts = CardAction.allCases.compactMap(\.shortcut).map { "\($0.modifiers.rawValue)-\($0.key)" }
        #expect(Set(shortcuts).count == shortcuts.count)
    }
}
