//! The due reminders (C2): a card due today or later has one pending local notification at 09:00 of that day, while
//! that time is ahead. The core is the only truth: after every change the pending list is rebuilt from the database and
//! the count is read back from the system (`lab.due-pending <count>`). Choosing a notification opens the Due screen.

use lab_core::{Db, board};

/// The hour of the day the reminder fires.
pub const HOUR: u32 = 9;

/// One reminder that should be pending.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Reminder {
    /// The card.
    pub card: i64,
    /// Its title.
    pub title: String,
    /// The calendar day `YYYY-MM-DD`.
    pub day: String,
}

/// A local day and hour, the moment reminders are judged against.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Now {
    /// Today as `YYYY-MM-DD`.
    pub today: String,
    /// The hour 0 to 23.
    pub hour: u32,
}

/// The reminders that should be pending at `now`: the dated cards whose 09:00 is still ahead, the earliest day first
/// (the system keeps the soonest when it has a limit).
pub fn wanted(db: &Db, now: &Now) -> lab_core::Result<Vec<Reminder>> {
    let mut out = Vec::new();
    for column in board::columns(db)? {
        for card in board::cards(db, column.id)? {
            let Some(day) = card.due else { continue };
            if day > now.today || (day == now.today && now.hour < HOUR) {
                out.push(Reminder {
                    card: card.id,
                    title: card.title,
                    day,
                });
            }
        }
    }
    out.sort_by(|a, b| a.day.cmp(&b.day).then(a.card.cmp(&b.card)));
    Ok(out)
}

/// The system's notification center, behind a port so the rules run without one.
pub trait Center {
    /// Asks for permission if it was never asked; `answered` runs once the system has an answer.
    fn ask(&self, answered: Box<dyn Fn() + Send>);
    /// Makes the pending list exactly `wanted` and returns the number the system then holds.
    fn replace(&self, wanted: &[Reminder]) -> usize;
}

/// Rebuilds the pending list and returns the line the port logs.
pub fn sync(db: &Db, center: &dyn Center, now: &Now) -> lab_core::Result<String> {
    let count = center.replace(&wanted(db, now)?);
    Ok(format!("lab.due-pending {count}"))
}

#[cfg(target_os = "macos")]
pub mod macos;

#[cfg(test)]
#[path = "tests/notify.rs"]
mod tests;
