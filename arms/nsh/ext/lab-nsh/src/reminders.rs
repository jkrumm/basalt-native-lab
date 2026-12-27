//! The due cards' local notifications: what TSX says should be pending is made the system's pending list, and the count is
//! read back from it (`lab.due-pending <count>`). Which cards those are is decided in `app/due.ts`.

use nsh_core::prelude::*;

/// A card's notification, at 09:00 local time of its day.
#[derive(Debug, Clone, PartialEq, Eq, JsObject)]
pub struct Reminder {
    /// The card.
    pub id: u32,
    /// The card's title.
    pub title: String,
    /// The day, `YYYY-MM-DD`.
    pub day: String,
}

/// The pending notifications of the due cards.
#[module]
pub struct Reminders;

#[module]
impl Reminders {
    /// Makes `wanted` the pending notifications, logs and returns how many the system then has. Await one call before the
    /// next. A headless test has no notification center and gets 0.
    pub async fn sync(wanted: Vec<Reminder>) -> Result<u32, String> {
        let headless = nsh_core::data_dir().is_none();
        crate::library::worker(move || {
            #[cfg(target_vendor = "apple")]
            let count = center::sync(headless, &wanted)?;
            #[cfg(not(target_vendor = "apple"))]
            let count = {
                let _ = (headless, wanted);
                0
            };
            crate::platform::log_due(count);
            println!("lab.due-pending {count}");
            Ok(count)
        })
        .await
    }
}

#[cfg(target_vendor = "apple")]
mod center {
    use std::ptr::NonNull;
    use std::sync::mpsc;
    use std::time::Duration;

    use block2::RcBlock;
    use objc2::rc::Retained;
    use objc2::runtime::AnyObject;
    use objc2_foundation::{
        NSArray, NSBundle, NSCalendar, NSCalendarIdentifierGregorian, NSDateComponents,
        NSDictionary, NSError, NSNumber, NSString,
    };
    use objc2_user_notifications::{
        UNAuthorizationStatus, UNCalendarNotificationTrigger, UNMutableNotificationContent,
        UNNotificationRequest, UNNotificationSettings, UNUserNotificationCenter,
    };

    use super::Reminder;

    const PREFIX: &str = "due-";
    const WAIT: Duration = Duration::from_secs(10);

    fn pending(center: &UNUserNotificationCenter) -> Result<Vec<String>, String> {
        let (send, receive) = mpsc::channel();
        let done = RcBlock::new(move |requests: NonNull<NSArray<UNNotificationRequest>>| {
            // SAFETY: the system passes a valid array for the duration of the call.
            let requests = unsafe { requests.as_ref() };
            let ids: Vec<String> = requests
                .iter()
                .map(|r| r.identifier().to_string())
                .filter(|id| id.starts_with(PREFIX))
                .collect();
            let _ = send.send(ids);
        });
        center.getPendingNotificationRequestsWithCompletionHandler(&done);
        receive
            .recv_timeout(WAIT)
            .map_err(|e| format!("pending notifications: {e}"))
    }

    /// Whether the system takes a request: without the permission an add fails.
    fn permitted(center: &UNUserNotificationCenter) -> Result<bool, String> {
        let (send, receive) = mpsc::channel();
        let done = RcBlock::new(move |settings: NonNull<UNNotificationSettings>| {
            // SAFETY: the system passes valid settings for the duration of the call.
            let status = unsafe { settings.as_ref() }.authorizationStatus();
            let _ = send.send(matches!(
                status,
                UNAuthorizationStatus::Authorized | UNAuthorizationStatus::Provisional
            ));
        });
        center.getNotificationSettingsWithCompletionHandler(&done);
        receive
            .recv_timeout(WAIT)
            .map_err(|e| format!("notification settings: {e}"))
    }

    fn request(reminder: &Reminder) -> Result<Retained<UNNotificationRequest>, String> {
        let mut parts = reminder.day.split('-').map(str::parse::<isize>);
        let (Some(Ok(year)), Some(Ok(month)), Some(Ok(day))) =
            (parts.next(), parts.next(), parts.next())
        else {
            return Err(format!("not a day: {:?}", reminder.day));
        };
        let at = NSDateComponents::new();
        // SAFETY: a constant Foundation defines.
        let gregorian = unsafe { NSCalendarIdentifierGregorian };
        at.setCalendar(NSCalendar::calendarWithIdentifier(gregorian).as_deref());
        at.setYear(year);
        at.setMonth(month);
        at.setDay(day);
        at.setHour(9);
        at.setMinute(0);
        let content = UNMutableNotificationContent::new();
        content.setTitle(&NSString::from_str(&reminder.title));
        content.setBody(&NSString::from_str("Due today"));
        // nsh 0.11.0's delegate reports a press to `Notifications.on("press")` for content that carries this key; without it
        // the press is another code's and TSX never hears it.
        let marker = NSString::from_str("nsh");
        let yes = NSNumber::new_bool(true);
        let info = NSDictionary::<NSString, AnyObject>::from_slices(&[&*marker], &[&*yes]);
        // SAFETY: a dictionary of string keys and a number is a property list, as userInfo takes it.
        unsafe { content.setUserInfo(info.cast_unchecked()) };
        let trigger =
            UNCalendarNotificationTrigger::triggerWithDateMatchingComponents_repeats(&at, false);
        Ok(
            UNNotificationRequest::requestWithIdentifier_content_trigger(
                &NSString::from_str(&format!("{PREFIX}{}", reminder.id)),
                &content,
                Some(&trigger),
            ),
        )
    }

    fn add(
        center: &UNUserNotificationCenter,
        request: &UNNotificationRequest,
    ) -> Result<(), String> {
        let (send, receive) = mpsc::channel();
        let done = RcBlock::new(move |error: *mut NSError| {
            // SAFETY: an error of the call or nil.
            let error = unsafe { error.as_ref() };
            let _ = send.send(error.map(|e| e.localizedDescription().to_string()));
        });
        center.addNotificationRequest_withCompletionHandler(request, Some(&done));
        match receive.recv_timeout(WAIT) {
            Ok(None) => Ok(()),
            Ok(Some(error)) => Err(format!("notification: {error}")),
            Err(e) => Err(format!("notification: {e}")),
        }
    }

    pub fn sync(headless: bool, wanted: &[Reminder]) -> Result<u32, String> {
        // The center ends an executable that has no bundle identifier.
        if headless || NSBundle::mainBundle().bundleIdentifier().is_none() {
            return Ok(0);
        }
        let center = UNUserNotificationCenter::currentNotificationCenter();
        let stale: Vec<_> = pending(&center)?
            .into_iter()
            .filter(|id| !wanted.iter().any(|w| *id == format!("{PREFIX}{}", w.id)))
            .map(|id| NSString::from_str(&id))
            .collect();
        center.removePendingNotificationRequestsWithIdentifiers(&NSArray::from_retained_slice(
            &stale,
        ));
        if permitted(&center)? {
            for reminder in wanted {
                add(&center, &*request(reminder)?)?;
            }
        }
        crate::library::narrow(pending(&center)?.len())
    }
}
