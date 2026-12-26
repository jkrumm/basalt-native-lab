// The system calls of due dates (C2): the platform's date picker inside a hosted view, the pending local
// notifications and the local clock. Compiled with ARC.
#import <Foundation/Foundation.h>
#import <UserNotifications/UserNotifications.h>
#import <TargetConditionals.h>
#import <os/log.h>
#if TARGET_OS_OSX
#import <AppKit/AppKit.h>
typedef NSDatePicker LabPicker;
typedef NSView LabView;
#else
#import <UIKit/UIKit.h>
typedef UIDatePicker LabPicker;
typedef UIView LabView;
#endif

static NSString *const kPrefix = @"lab.due.";

static NSCalendar *lab_calendar(void) {
  NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
  calendar.timeZone = [NSTimeZone localTimeZone];
  return calendar;
}

// year * 1000000 + month * 10000 + day * 100 + hour, local time.
long long lab_local_now(void) {
  NSDateComponents *c = [lab_calendar()
      components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour
        fromDate:[NSDate date]];
  return (long long)c.year * 1000000 + c.month * 10000 + c.day * 100 + c.hour;
}

static LabPicker *lab_find_picker(LabView *host) {
  for (LabView *view in host.subviews) {
    if ([view isKindOfClass:[LabPicker class]]) return (LabPicker *)view;
  }
  return nil;
}

// Puts the platform's date control into the hosted view, showing the given day. Main thread.
void lab_picker_attach(void *host_ptr, int year, int month, int day) {
  LabView *host = (__bridge LabView *)host_ptr;
  if (lab_find_picker(host) != nil) return;
  NSDateComponents *c = [NSDateComponents new];
  c.year = year;
  c.month = month;
  c.day = day;
  c.hour = 12;
  LabPicker *picker = [[LabPicker alloc] initWithFrame:host.bounds];
  picker.calendar = lab_calendar();
  picker.timeZone = [NSTimeZone localTimeZone];
#if TARGET_OS_OSX
  picker.datePickerStyle = NSDatePickerStyleClockAndCalendar;
  picker.datePickerElements = NSDatePickerElementFlagYearMonthDay;
  picker.bordered = NO;
  picker.dateValue = [lab_calendar() dateFromComponents:c];
  picker.accessibilityLabel = @"Due date";
#else
  picker.datePickerMode = UIDatePickerModeDate;
  picker.preferredDatePickerStyle = UIDatePickerStyleInline;
  picker.date = [lab_calendar() dateFromComponents:c];
  picker.accessibilityLabel = @"Due date";
#endif
  [host addSubview:picker];
}

// The picked day as year * 10000 + month * 100 + day, 0 without a picker. Main thread.
int lab_picker_value(void *host_ptr) {
  LabPicker *picker = lab_find_picker((__bridge LabView *)host_ptr);
  if (picker == nil) return 0;
#if TARGET_OS_OSX
  NSDate *date = picker.dateValue;
#else
  NSDate *date = picker.date;
#endif
  NSDateComponents *c = [lab_calendar()
      components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
        fromDate:date];
  return (int)(c.year * 10000 + c.month * 100 + c.day);
}

// UNUserNotificationCenter throws outside an app bundle (tests, headless tooling).
static BOOL lab_bundled(void) {
  NSBundle *bundle = [NSBundle mainBundle];
  return bundle.bundleIdentifier != nil && [bundle.bundlePath hasSuffix:@".app"];
}

static dispatch_queue_t lab_queue(void) {
  static dispatch_queue_t queue;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    queue = dispatch_queue_create("com.jkrumm.basaltlab.due", DISPATCH_QUEUE_SERIAL);
  });
  return queue;
}

static NSArray<NSString *> *lab_pending(UNUserNotificationCenter *center) {
  __block NSMutableArray<NSString *> *ids = [NSMutableArray new];
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [center getPendingNotificationRequestsWithCompletionHandler:^(NSArray<UNNotificationRequest *> *requests) {
    for (UNNotificationRequest *request in requests) {
      if ([request.identifier hasPrefix:kPrefix]) [ids addObject:request.identifier];
    }
    dispatch_semaphore_signal(done);
  }];
  dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
  return ids;
}

// Lines of "card\tyear\tmonth\tday\ttitle": exactly these are pending afterwards, each at 09:00 of its day.
void lab_due_sync(const char *list, int ask) {
  if (!lab_bundled()) return;
  NSString *text = [NSString stringWithUTF8String:list];
  if (text == nil) {
    NSLog(@"lab: due: the list is not UTF-8");
    return;
  }
  dispatch_async(lab_queue(), ^{
    UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
    if (ask) {
      dispatch_semaphore_t answered = dispatch_semaphore_create(0);
      [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound
                            completionHandler:^(__unused BOOL granted, NSError *error) {
                              if (error != nil) NSLog(@"lab: due: permission: %@", error);
                              dispatch_semaphore_signal(answered);
                            }];
      dispatch_semaphore_wait(answered, DISPATCH_TIME_FOREVER);
    }
    NSMutableDictionary<NSString *, NSArray<NSString *> *> *wanted = [NSMutableDictionary new];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
      NSArray<NSString *> *fields = [line componentsSeparatedByString:@"\t"];
      if (fields.count == 5) wanted[[kPrefix stringByAppendingString:fields[0]]] = fields;
    }
    NSMutableArray<NSString *> *stale = [NSMutableArray new];
    for (NSString *identifier in lab_pending(center)) {
      if (wanted[identifier] == nil) [stale addObject:identifier];
    }
    if (stale.count > 0) [center removePendingNotificationRequestsWithIdentifiers:stale];
    for (NSString *identifier in wanted) {
      NSArray<NSString *> *fields = wanted[identifier];
      NSDateComponents *at = [NSDateComponents new];
      at.calendar = lab_calendar();
      at.year = fields[1].integerValue;
      at.month = fields[2].integerValue;
      at.day = fields[3].integerValue;
      at.hour = 9;
      at.minute = 0;
      UNMutableNotificationContent *content = [UNMutableNotificationContent new];
      content.title = fields[4];
      content.body = @"Due today";
      content.sound = [UNNotificationSound defaultSound];
      UNNotificationRequest *request = [UNNotificationRequest
          requestWithIdentifier:identifier
                        content:content
                        trigger:[UNCalendarNotificationTrigger triggerWithDateMatchingComponents:at repeats:NO]];
      dispatch_semaphore_t added = dispatch_semaphore_create(0);
      [center addNotificationRequest:request
               withCompletionHandler:^(NSError *error) {
                 if (error != nil) NSLog(@"lab: due: %@: %@", identifier, error);
                 dispatch_semaphore_signal(added);
               }];
      dispatch_semaphore_wait(added, DISPATCH_TIME_FOREVER);
    }
    long count = (long)lab_pending(center).count;
    os_log_t log = os_log_create("com.jkrumm.basaltlab", "due");
    os_log(log, "lab.due-pending %{public}ld", count);
    fprintf(stderr, "lab.due-pending %ld\n", count);
  });
}
