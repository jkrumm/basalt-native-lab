//! Due dates (C2): the calendar day, the groups of the "Due" screen, which local notifications are pending and the
//! port that hands them to the system. Nothing here draws.

use lab_core::board::Card;

/// Pending notifications at most: iOS keeps 64 per app.
pub const PENDING_MAX: usize = if cfg!(target_os = "ios") {
    64
} else {
    usize::MAX
};
/// The hour of the due day at which its notification fires.
const HOUR: u32 = 9;

/// A calendar day of the Gregorian calendar, ordered by date.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub struct Day {
    pub year: i32,
    pub month: u32,
    pub day: u32,
}

impl Day {
    /// Reads the core's `YYYY-MM-DD`.
    pub fn parse(text: &str) -> Option<Self> {
        let mut parts = text.splitn(3, '-');
        let year = parts.next()?.parse().ok()?;
        let month = parts.next()?.parse().ok()?;
        let day = parts.next()?.parse().ok()?;
        ((1..=12).contains(&month) && (1..=31).contains(&day)).then_some(Self { year, month, day })
    }

    pub fn iso(self) -> String {
        format!("{:04}-{:02}-{:02}", self.year, self.month, self.day)
    }

    /// Day and short month, the badge's text.
    pub fn short(self) -> String {
        const MONTHS: [&str; 12] = [
            "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
        ];
        format!("{} {}", self.day, MONTHS[self.month as usize - 1])
    }

    /// Days since 1970-01-01 (Howard Hinnant's days_from_civil).
    fn number(self) -> i64 {
        let y = i64::from(self.year) - i64::from(self.month <= 2);
        let era = y.div_euclid(400);
        let yoe = y - era * 400;
        let mp = i64::from((self.month + 9) % 12);
        let doy = (153 * mp + 2) / 5 + i64::from(self.day) - 1;
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        era * 146_097 + doe - 719_468
    }

    /// The day `days` after this one.
    pub fn plus(self, days: i64) -> Self {
        let z = self.number() + days + 719_468;
        let era = z.div_euclid(146_097);
        let doe = z - era * 146_097;
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
        let mp = (5 * doy + 2) / 153;
        let day = (doy - (153 * mp + 2) / 5 + 1) as u32;
        let month = if mp < 10 { mp + 3 } else { mp - 9 } as u32;
        let year = (yoe + era * 400 + i64::from(month <= 2)) as i32;
        Self { year, month, day }
    }
}

/// The local date and time of day.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Now {
    pub day: Day,
    pub hour: u32,
}

/// The groups of the "Due" screen, in their order.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Group {
    Overdue,
    Today,
    Week,
    Later,
}

impl Group {
    pub const ALL: [Group; 4] = [Group::Overdue, Group::Today, Group::Week, Group::Later];

    pub fn title(self) -> &'static str {
        match self {
            Group::Overdue => "Overdue",
            Group::Today => "Today",
            Group::Week => "Next 7 days",
            Group::Later => "Later",
        }
    }

    pub fn of(due: Day, today: Day) -> Self {
        if due < today {
            Group::Overdue
        } else if due == today {
            Group::Today
        } else if due <= today.plus(7) {
            Group::Week
        } else {
            Group::Later
        }
    }
}

/// A card with a due date.
#[derive(Debug, Clone, Copy)]
pub struct Dated<'a> {
    pub card: &'a Card,
    pub due: Day,
}

/// Every card with a due date, ordered by date, then title, then id.
pub fn dated<'a>(cards: impl IntoIterator<Item = &'a Card>) -> Vec<Dated<'a>> {
    let mut out: Vec<Dated<'a>> = cards
        .into_iter()
        .filter_map(|card| {
            let due = Day::parse(card.due.as_deref()?)?;
            Some(Dated { card, due })
        })
        .collect();
    out.sort_by(|a, b| (a.due, &a.card.title, a.card.id).cmp(&(b.due, &b.card.title, b.card.id)));
    out
}

/// The groups that hold a card, each with its cards in order.
pub fn grouped<'a>(
    cards: impl IntoIterator<Item = &'a Card>,
    today: Day,
) -> Vec<(Group, Vec<Dated<'a>>)> {
    let all = dated(cards);
    Group::ALL
        .into_iter()
        .filter_map(|group| {
            let rows: Vec<Dated<'a>> = all
                .iter()
                .copied()
                .filter(|d| Group::of(d.due, today) == group)
                .collect();
            (!rows.is_empty()).then_some((group, rows))
        })
        .collect()
}

/// One pending notification: 09:00 of the card's due day.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Reminder {
    pub card: i64,
    pub day: Day,
    pub title: String,
}

/// The notifications that are to be pending: every card due today or later whose 09:00 is still ahead, the earliest
/// [`PENDING_MAX`] of them.
pub fn reminders<'a>(cards: impl IntoIterator<Item = &'a Card>, now: Now) -> Vec<Reminder> {
    dated(cards)
        .into_iter()
        .filter(|d| d.due > now.day || (d.due == now.day && now.hour < HOUR))
        .take(PENDING_MAX)
        .map(|d| Reminder {
            card: d.card.id,
            day: d.due,
            title: d.card.title.clone(),
        })
        .collect()
}

/// The system's pending notifications.
pub trait Notifier {
    /// Makes exactly `pending` pending and logs `lab.due-pending <count>`, the count read back from the system. `ask`
    /// asks for permission first, which the system shows once.
    fn sync(&mut self, pending: &[Reminder], ask: bool);
}

/// The prefix of a notification's id; the rest is the card's.
pub const ID_PREFIX: &str = "lab.due.";
