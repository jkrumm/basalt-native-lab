//! `lab.date-picker`, the platform's date control: an `NSDatePicker` with its calendar on the Mac, an inline
//! `UIDatePicker` on the iPhone. The prop `value` is a day, `YYYY-MM-DD`; `change` reports the user's pick as `{ value }`.

pub const NAME: &str = "lab.date-picker";

#[cfg(target_vendor = "apple")]
mod day {
    use objc2::rc::Retained;
    use objc2_foundation::{
        NSCalendar, NSCalendarIdentifierGregorian, NSCalendarUnit, NSDate, NSDateComponents,
    };

    fn gregorian() -> Option<Retained<NSCalendar>> {
        // SAFETY: a constant Foundation defines.
        NSCalendar::calendarWithIdentifier(unsafe { NSCalendarIdentifierGregorian })
    }

    /// The day at noon: midnight is missing where summer time starts at it.
    pub fn date(day: &str) -> Option<Retained<NSDate>> {
        let mut parts = day.split('-').map(|p| p.parse::<isize>().ok());
        let at = NSDateComponents::new();
        at.setYear(parts.next()??);
        at.setMonth(parts.next()??);
        at.setDay(parts.next()??);
        at.setHour(12);
        gregorian()?.dateFromComponents(&at)
    }

    pub fn iso(date: &NSDate) -> Option<String> {
        let parts = gregorian()?.components_fromDate(
            NSCalendarUnit::Year | NSCalendarUnit::Month | NSCalendarUnit::Day,
            date,
        );
        Some(format!(
            "{:04}-{:02}-{:02}",
            parts.year(),
            parts.month(),
            parts.day()
        ))
    }
}

#[cfg(target_os = "macos")]
pub mod mac {
    use std::rc::Rc;

    use nsh_core::JsonValue;
    use nsh_platform_macos::{ComponentContext, Components, NativeComponent};
    use objc2::rc::Retained;
    use objc2::runtime::AnyObject;
    use objc2::{DefinedClass, MainThreadMarker, MainThreadOnly, define_class, msg_send, sel};
    use objc2_app_kit::{
        NSAccessibility, NSDatePicker, NSDatePickerElementFlags, NSDatePickerStyle, NSView,
    };
    use objc2_foundation::{NSObject, NSString};

    struct Ivars {
        context: ComponentContext,
    }

    define_class!(
        // SAFETY: NSObject has no subclassing requirements and the type has no Drop.
        #[unsafe(super(NSObject))]
        #[thread_kind = MainThreadOnly]
        #[name = "LabDatePickerTarget"]
        #[ivars = Ivars]
        struct Target;

        impl Target {
            #[unsafe(method(changed:))]
            fn changed(&self, picker: &NSDatePicker) {
                if let Some(value) = super::day::iso(&picker.dateValue()) {
                    self.ivars().context.emit("change", serde_json::json!({ "value": value }));
                }
            }
        }
    );

    struct Picker {
        picker: Retained<NSDatePicker>,
        /// The picker does not retain its target.
        _target: Retained<Target>,
    }

    impl NativeComponent for Picker {
        fn view(&self) -> Retained<NSView> {
            Retained::into_super(Retained::into_super(self.picker.clone()))
        }

        fn set_prop(&mut self, name: &str, value: Option<&JsonValue>) {
            if name == "value"
                && let Some(date) = value.and_then(JsonValue::as_str).and_then(super::day::date)
            {
                self.picker.setDateValue(&date);
            }
        }

        fn command(&mut self, _name: &str, _args: &JsonValue) {}
    }

    pub fn register(components: &Components) {
        components.register(
            super::NAME,
            Rc::new(|context: ComponentContext| -> Box<dyn NativeComponent> {
                // nsh makes components on the main thread.
                let mtm = MainThreadMarker::new().expect("components are made on the main thread");
                let target = Target::alloc(mtm).set_ivars(Ivars {
                    context: context.clone(),
                });
                // SAFETY: NSObject's designated initializer.
                let target: Retained<Target> = unsafe { msg_send![super(target), init] };
                let picker = NSDatePicker::new(mtm);
                picker.setDatePickerStyle(NSDatePickerStyle::ClockAndCalendar);
                picker.setDatePickerElements(NSDatePickerElementFlags::YearMonthDay);
                picker.setAccessibilityLabel(Some(&NSString::from_str("Due date")));
                let object: &AnyObject = &target;
                // SAFETY: the target outlives the picker and has this action.
                unsafe {
                    picker.setTarget(Some(object));
                    picker.setAction(Some(sel!(changed:)));
                }
                let size = picker.fittingSize();
                context.set_size(size.width as f32, size.height as f32);
                Box::new(Picker {
                    picker,
                    _target: target,
                })
            }),
        );
    }
}

#[cfg(target_os = "ios")]
pub mod ios {
    use std::ptr::NonNull;
    use std::rc::Rc;

    use block2::RcBlock;
    use nsh_core::JsonValue;
    use nsh_platform_ios::{ComponentContext, Components, NativeComponent};
    use objc2::MainThreadMarker;
    use objc2::rc::{Retained, Weak};
    use objc2_core_foundation::CGSize;
    use objc2_ui_kit::{
        UIAction, UIControlEvents, UIDatePicker, UIDatePickerMode, UIDatePickerStyle, UIView,
    };

    struct Picker {
        picker: Retained<UIDatePicker>,
    }

    impl NativeComponent for Picker {
        fn view(&self) -> &UIView {
            &self.picker
        }

        fn set_prop(&mut self, name: &str, value: Option<&JsonValue>) {
            if name == "value"
                && let Some(date) = value.and_then(JsonValue::as_str).and_then(super::day::date)
            {
                self.picker.setDate_animated(&date, false);
            }
        }

        fn command(&mut self, _name: &str, _args: &JsonValue) {}
    }

    pub fn register(components: &Components) {
        components.register(
            super::NAME,
            Rc::new(|context: ComponentContext| -> Box<dyn NativeComponent> {
                // nsh makes components on the main thread.
                let mtm = MainThreadMarker::new().expect("components are made on the main thread");
                let picker = UIDatePicker::new(mtm);
                picker.setDatePickerMode(UIDatePickerMode::Date);
                picker.setPreferredDatePickerStyle(UIDatePickerStyle::Inline);
                let weak = Weak::from_retained(&picker);
                let emit = context.clone();
                let handler = RcBlock::new(move |_: NonNull<UIAction>| {
                    if let Some(value) = weak.load().and_then(|p| super::day::iso(&p.date())) {
                        emit.emit("change", serde_json::json!({ "value": value }));
                    }
                });
                // SAFETY: the action copies the block, which lives as long as the picker's action.
                let action = unsafe { UIAction::actionWithHandler(RcBlock::as_ptr(&handler), mtm) };
                picker.addAction_forControlEvents(&action, UIControlEvents::ValueChanged);
                let size = picker.sizeThatFits(CGSize::new(320.0, 0.0));
                context.set_size(size.width as f32, size.height as f32);
                Box::new(Picker { picker })
            }),
        );
    }
}
