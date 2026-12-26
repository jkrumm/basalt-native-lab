// lab.ready, lab.presented and lab.stall (PROTOCOL.md section 4): signpost events in subsystem com.jkrumm.basaltlab, category
// Points of Interest, so Instruments and `log stream --signpost` list them.
#include <os/log.h>
#include <os/signpost.h>

static os_log_t lab_log;

void lab_signpost_init(void) {
    lab_log = os_log_create("com.jkrumm.basaltlab", OS_LOG_CATEGORY_POINTS_OF_INTEREST);
}

void lab_signpost_ready(void) {
    os_signpost_event_emit(lab_log, OS_SIGNPOST_ID_EXCLUSIVE, "lab.ready");
}

void lab_signpost_presented(void) {
    os_signpost_event_emit(lab_log, OS_SIGNPOST_ID_EXCLUSIVE, "lab.presented");
}

void lab_signpost_stall(void) {
    os_signpost_event_emit(lab_log, OS_SIGNPOST_ID_EXCLUSIVE, "lab.stall");
}

// A line of the unified log with its text public, which `log stream` reads by predicate.
void lab_log_line(const char *line) {
    os_log(lab_log, "%{public}s", line);
}
