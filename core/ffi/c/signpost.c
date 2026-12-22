// lab.ready and lab.presented (PROTOCOL.md section 4): signpost events in subsystem com.jkrumm.basaltlab, category
// Points of Interest, so Instruments and `log stream --signpost` list them.
#include <dispatch/dispatch.h>
#include <os/log.h>
#include <os/signpost.h>

static os_log_t lab_log(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        log = os_log_create("com.jkrumm.basaltlab", OS_LOG_CATEGORY_POINTS_OF_INTEREST);
    });
    return log;
}

// `screen` is a NUL-terminated string that outlives the call.
void lab_ffi_signpost_ready(const char *screen) {
    os_signpost_event_emit(lab_log(), OS_SIGNPOST_ID_EXCLUSIVE, "lab.ready", "%{public}s", screen);
}

void lab_ffi_signpost_presented(void) {
    os_signpost_event_emit(lab_log(), OS_SIGNPOST_ID_EXCLUSIVE, "lab.presented");
}
