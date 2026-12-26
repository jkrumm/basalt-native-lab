//! The macOS side: `UNUserNotificationCenter`. The center exists only inside an app bundle.
#![allow(unsafe_code)]

use std::{
    collections::HashSet,
    ptr::NonNull,
    sync::{OnceLock, atomic::AtomicBool, atomic::Ordering, mpsc},
    time::Duration,
};

use block2::{DynBlock, RcBlock};
use objc2::{
    ClassType, define_class, msg_send,
    rc::Retained,
    runtime::{Bool, NSObject, NSObjectProtocol, ProtocolObject},
};
use objc2_foundation::{
    NSArray, NSBundle, NSCalendar, NSCalendarIdentifierGregorian, NSCalendarUnit, NSDate,
    NSDateComponents, NSError, NSString,
};
use objc2_user_notifications::{
    UNAuthorizationOptions, UNAuthorizationStatus, UNCalendarNotificationTrigger,
    UNMutableNotificationContent, UNNotification, UNNotificationPresentationOptions,
    UNNotificationRequest, UNNotificationResponse, UNNotificationSettings,
    UNUserNotificationCenter, UNUserNotificationCenterDelegate,
};
use tauri::{AppHandle, Emitter, Manager};

use super::{Center, HOUR, Now, Reminder};
use crate::{signpost, state::Lab, tray};

/// The event that tells the page a notification was chosen.
pub const OPENED: &str = "lab-due";

/// How long the system gets to answer before the count is read anyway.
const PATIENCE: Duration = Duration::from_secs(5);

/// A notification was chosen and the page has not yet taken it (it may still be loading).
static CHOSEN: AtomicBool = AtomicBool::new(false);
static APP: OnceLock<AppHandle> = OnceLock::new();
static QUEUE: OnceLock<mpsc::Sender<bool>> = OnceLock::new();

/// Takes the pending "a notification was chosen".
pub fn take_chosen() -> bool {
    CHOSEN.swap(false, Ordering::SeqCst)
}

fn bundled() -> bool {
    NSBundle::mainBundle().bundleIdentifier().is_some()
}

define_class!(
    #[unsafe(super(NSObject))]
    #[name = "LabNotificationDelegate"]
    struct Delegate;

    unsafe impl NSObjectProtocol for Delegate {}

    unsafe impl UNUserNotificationCenterDelegate for Delegate {
        #[unsafe(method(userNotificationCenter:willPresentNotification:withCompletionHandler:))]
        fn will_present(
            &self,
            _center: &UNUserNotificationCenter,
            _notification: &UNNotification,
            done: &DynBlock<dyn Fn(UNNotificationPresentationOptions)>,
        ) {
            done.call((UNNotificationPresentationOptions::Banner
                | UNNotificationPresentationOptions::List
                | UNNotificationPresentationOptions::Sound,));
        }

        #[unsafe(method(userNotificationCenter:didReceiveNotificationResponse:withCompletionHandler:))]
        fn did_receive(
            &self,
            _center: &UNUserNotificationCenter,
            _response: &UNNotificationResponse,
            done: &DynBlock<dyn Fn()>,
        ) {
            CHOSEN.store(true, Ordering::SeqCst);
            if let Some(app) = APP.get() {
                let handle = app.clone();
                let _ = app.run_on_main_thread(move || tray::open(&handle));
                let _ = app.emit(OPENED, ());
            }
            done.call(());
        }
    }
);

/// Sets the delegate. Call before the app finishes launching, so a click that launched it is heard.
pub fn listen() {
    if !bundled() {
        return;
    }
    // SAFETY: `new` of an NSObject subclass without ivars.
    let delegate: Retained<Delegate> = unsafe { msg_send![Delegate::class(), new] };
    UNUserNotificationCenter::currentNotificationCenter()
        .setDelegate(Some(ProtocolObject::from_ref(&*delegate)));
    // The center holds its delegate weakly and the app needs it until it exits.
    std::mem::forget(delegate);
}

/// Starts the one thread that talks to the center, and rebuilds the pending list once.
pub fn start(app: &AppHandle) {
    let _ = APP.set(app.clone());
    if !bundled() {
        return;
    }
    let (send, receive) = mpsc::channel::<bool>();
    if QUEUE.set(send).is_err() {
        return;
    }
    let app = app.clone();
    std::thread::spawn(move || {
        while let Ok(mut ask) = receive.recv() {
            // Changes that queued up while the last rebuild ran are one rebuild.
            while let Ok(more) = receive.try_recv() {
                ask |= more;
            }
            if ask {
                // The rebuild follows the answer, so the first line logged is the count after it.
                System.ask(Box::new(|| changed(false)));
                continue;
            }
            let now = System::now();
            match app
                .state::<Lab>()
                .with_db_mut(|db| super::sync(db, &System, &now))
            {
                Ok(line) => signpost::log_line(&line),
                Err(e) => eprintln!("lab: due reminders: {e}"),
            }
        }
    });
    changed(false);
}

/// The board changed; `first_date` asks for permission before the rebuild.
pub fn changed(first_date: bool) {
    if let Some(queue) = QUEUE.get() {
        let _ = queue.send(first_date);
    }
}

/// The system's center.
struct System;

fn calendar() -> Option<Retained<NSCalendar>> {
    // SAFETY: a constant of Foundation.
    NSCalendar::calendarWithIdentifier(unsafe { NSCalendarIdentifierGregorian })
}

impl System {
    fn now() -> Now {
        let parts = calendar().map(|calendar| {
            calendar.components_fromDate(
                NSCalendarUnit::Year
                    | NSCalendarUnit::Month
                    | NSCalendarUnit::Day
                    | NSCalendarUnit::Hour,
                &NSDate::now(),
            )
        });
        match parts {
            Some(parts) => Now {
                today: format!(
                    "{:04}-{:02}-{:02}",
                    parts.year(),
                    parts.month(),
                    parts.day()
                ),
                hour: u32::try_from(parts.hour()).unwrap_or(0),
            },
            // No Gregorian calendar: nothing is ahead.
            None => Now {
                today: "9999-12-31".to_owned(),
                hour: HOUR,
            },
        }
    }
}

/// One identifier per card, day and title, so a change of any of them is a new request.
fn identifier(reminder: &Reminder) -> String {
    format!("card-{}-{}-{}", reminder.card, reminder.day, reminder.title)
}

fn request(reminder: &Reminder) -> Option<Retained<UNNotificationRequest>> {
    let mut parts = reminder.day.split('-').map(str::parse::<isize>);
    let (Some(Ok(year)), Some(Ok(month)), Some(Ok(day))) =
        (parts.next(), parts.next(), parts.next())
    else {
        return None;
    };
    let when = NSDateComponents::new();
    when.setCalendar(calendar().as_deref());
    when.setYear(year);
    when.setMonth(month);
    when.setDay(day);
    when.setHour(HOUR as isize);
    when.setMinute(0);
    let content = UNMutableNotificationContent::new();
    content.setTitle(&NSString::from_str(&reminder.title));
    content.setBody(&NSString::from_str("Due today"));
    let trigger =
        UNCalendarNotificationTrigger::triggerWithDateMatchingComponents_repeats(&when, false);
    Some(
        UNNotificationRequest::requestWithIdentifier_content_trigger(
            &NSString::from_str(&identifier(reminder)),
            &content,
            Some(&trigger),
        ),
    )
}

/// The identifiers the system holds as pending.
fn pending(center: &UNUserNotificationCenter) -> Vec<String> {
    let (send, receive) = mpsc::channel();
    let block = RcBlock::new(move |list: NonNull<NSArray<UNNotificationRequest>>| {
        // SAFETY: the system hands a valid array for the length of the call.
        let list = unsafe { list.as_ref() };
        let ids: Vec<String> = list.iter().map(|r| r.identifier().to_string()).collect();
        let _ = send.send(ids);
    });
    center.getPendingNotificationRequestsWithCompletionHandler(&block);
    receive.recv_timeout(PATIENCE).unwrap_or_default()
}

fn authorized(center: &UNUserNotificationCenter) -> bool {
    let (send, receive) = mpsc::channel();
    let block = RcBlock::new(move |settings: NonNull<UNNotificationSettings>| {
        // SAFETY: the system hands a valid object for the length of the call.
        let status = unsafe { settings.as_ref() }.authorizationStatus();
        let _ = send.send(status);
    });
    center.getNotificationSettingsWithCompletionHandler(&block);
    matches!(
        receive.recv_timeout(PATIENCE),
        Ok(UNAuthorizationStatus::Authorized | UNAuthorizationStatus::Provisional)
    )
}

impl Center for System {
    fn ask(&self, answered: Box<dyn Fn() + Send>) {
        let block = RcBlock::new(move |_granted: Bool, _error: *mut NSError| answered());
        UNUserNotificationCenter::currentNotificationCenter()
            .requestAuthorizationWithOptions_completionHandler(
                UNAuthorizationOptions::Alert | UNAuthorizationOptions::Sound,
                &block,
            );
    }

    /// Removes what should no longer be pending and adds only what is not: the system loses requests that are added
    /// again under an identifier it already holds.
    fn replace(&self, wanted: &[Reminder]) -> usize {
        let center = UNUserNotificationCenter::currentNotificationCenter();
        // Without a permission nothing is delivered, and the requests would only use up the burst the system takes.
        if !authorized(&center) {
            return pending(&center).len();
        }
        let held: HashSet<String> = pending(&center).into_iter().collect();
        let keep: HashSet<String> = wanted.iter().map(identifier).collect();
        let stale: Vec<Retained<NSString>> = held
            .difference(&keep)
            .map(|id| NSString::from_str(id))
            .collect();
        center.removePendingNotificationRequestsWithIdentifiers(&NSArray::from_retained_slice(
            &stale,
        ));
        let (send, receive) = mpsc::channel();
        let mut waiting = 0;
        // The system drops requests of a large burst, the earlier ones first: the soonest days go in last.
        for request in wanted
            .iter()
            .rev()
            .filter(|r| !held.contains(&identifier(r)))
            .filter_map(request)
        {
            let send = send.clone();
            let done = RcBlock::new(move |error: *mut NSError| {
                // SAFETY: the system hands a valid error or null for the length of the call.
                if let Some(error) = unsafe { error.as_ref() } {
                    eprintln!("lab: due reminders: {}", error.localizedDescription());
                }
                let _ = send.send(());
            });
            center.addNotificationRequest_withCompletionHandler(&request, Some(&done));
            waiting += 1;
        }
        for _ in 0..waiting {
            if receive.recv_timeout(PATIENCE).is_err() {
                break;
            }
        }
        pending(&center).len()
    }
}
