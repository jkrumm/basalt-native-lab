import Foundation
import LabCore

/// A card's due date is a calendar day `YYYY-MM-DD`; it never becomes a time except to fill the date control.
public enum DueDay {
    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    public static func string(_ date: Date, calendar: Calendar = calendar) -> String {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }

    /// The year, month and day of a stored value.
    public static func components(_ day: String) -> DateComponents? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return DateComponents(year: parts[0], month: parts[1], day: parts[2])
    }

    /// Noon of the day, so no change of the clocks moves it to another one.
    public static func date(_ day: String, calendar: Calendar = calendar) -> Date? {
        guard var parts = components(day) else { return nil }
        parts.hour = 12
        return calendar.date(from: parts)
    }

    public static func today(now: Date = .now, calendar: Calendar = calendar) -> String {
        string(now, calendar: calendar)
    }

    public static func adding(_ days: Int, to day: String, calendar: Calendar = calendar) -> String {
        guard let date = date(day, calendar: calendar),
            let moved = calendar.date(byAdding: .day, value: days, to: date)
        else { return day }
        return string(moved, calendar: calendar)
    }

    /// Day and short month, as the badge shows it.
    public static func label(_ day: String) -> String {
        date(day)?.formatted(.dateTime.day().month(.abbreviated)) ?? day
    }
}

/// The groups of the Due screen, in the order it shows them.
public enum DueGroup: CaseIterable, Sendable {
    case overdue, today, nextSevenDays, later

    public var title: String {
        switch self {
        case .overdue: "Overdue"
        case .today: "Today"
        case .nextSevenDays: "Next 7 days"
        case .later: "Later"
        }
    }

    public static func of(_ day: String, today: String) -> DueGroup {
        if day < today { return .overdue }
        if day == today { return .today }
        return day <= DueDay.adding(7, to: today) ? .nextSevenDays : .later
    }

    public struct Section: Identifiable, Sendable {
        public let id: DueGroup
        public let cards: [Card]
    }

    /// Every card with a due date, by date then title; an empty group is left out.
    public static func sections(_ cards: [Card], today: String = DueDay.today()) -> [Section] {
        let dated = cards.compactMap { card in card.due.map { (day: $0, card: card) } }
            .sorted {
                if $0.day != $1.day { return $0.day < $1.day }
                let order = $0.card.title.localizedStandardCompare($1.card.title)
                return order == .orderedSame ? $0.card.id < $1.card.id : order == .orderedAscending
            }
        let grouped = Dictionary(grouping: dated) { of($0.day, today: today) }
        return allCases.compactMap { group in
            grouped[group].map { Section(id: group, cards: $0.map(\.card)) }
        }
    }
}
