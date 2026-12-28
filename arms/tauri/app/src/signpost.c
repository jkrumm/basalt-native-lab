// lab.ready, lab.presented and lab.stall (PROTOCOL.md section 4): signpost events in subsystem com.jkrumm.basaltlab, category
// Points of Interest, so Instruments and `log stream --signpost` list them.
// Each is also a line in the file labdrive names in LAB_SIGNPOSTS: the live signpost stream needs an administrator.
#include <mach/mach_time.h>
#include <os/log.h>
#include <os/signpost.h>
#include <stdio.h>
#include <stdlib.h>

static os_log_t lab_log;

static void lab_stamp(const char *name) {
    const char *path = getenv("LAB_SIGNPOSTS");
    if (path == NULL) return;
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    double ms = (double)mach_continuous_time() * timebase.numer / timebase.denom / 1e6;
    FILE *file = fopen(path, "a");
    if (file == NULL) {
        perror("lab: stamps");
        return;
    }
    fprintf(file, "{\"signpost\":\"%s\",\"t\":%.1f}\n", name, ms);
    fclose(file);
}

void lab_signpost_init(void) {
    lab_log = os_log_create("com.jkrumm.basaltlab", OS_LOG_CATEGORY_POINTS_OF_INTEREST);
}

void lab_signpost_ready(void) {
    os_signpost_event_emit(lab_log, OS_SIGNPOST_ID_EXCLUSIVE, "lab.ready");
    lab_stamp("lab.ready");
}

void lab_signpost_presented(void) {
    os_signpost_event_emit(lab_log, OS_SIGNPOST_ID_EXCLUSIVE, "lab.presented");
    lab_stamp("lab.presented");
}

void lab_signpost_stall(void) {
    os_signpost_event_emit(lab_log, OS_SIGNPOST_ID_EXCLUSIVE, "lab.stall");
    lab_stamp("lab.stall");
}
