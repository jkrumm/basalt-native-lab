// The C side of the port (PROTOCOL.md section 4): the lab.ready, lab.presented and lab.stall signposts in subsystem
// com.jkrumm.basaltlab (category Points of Interest), the continuous clock, the process start time and the footprint.
// The row's os_signpost 0.2.0 crate does not exist on crates.io, so the calls are this shim.
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <os/log.h>
#include <os/signpost.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>

static os_log_t lab_log(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      log = os_log_create("com.jkrumm.basaltlab", OS_LOG_CATEGORY_POINTS_OF_INTEREST);
    });
    return log;
}

void lab_signpost_ready(void) { os_signpost_event_emit(lab_log(), OS_SIGNPOST_ID_EXCLUSIVE, "lab.ready"); }
void lab_signpost_presented(void) { os_signpost_event_emit(lab_log(), OS_SIGNPOST_ID_EXCLUSIVE, "lab.presented"); }
void lab_signpost_stall(void) { os_signpost_event_emit(lab_log(), OS_SIGNPOST_ID_EXCLUSIVE, "lab.stall"); }

double lab_now_ms(void) {
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    return (double)mach_continuous_time() * timebase.numer / timebase.denom / 1e6;
}

// The kernel's process start time (wall clock) moved onto the continuous clock; a negative value when it does not answer.
double lab_process_start_ms(void) {
    int name[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    struct kinfo_proc info;
    size_t size = sizeof info;
    struct timeval wall;
    if (sysctl(name, 4, &info, &size, NULL, 0) != 0 || gettimeofday(&wall, NULL) != 0) {
        return -1;
    }
    struct timeval start = info.kp_proc.p_un.__p_starttime;
    double age = (double)(wall.tv_sec - start.tv_sec) * 1000 + (double)(wall.tv_usec - start.tv_usec) / 1000;
    return lab_now_ms() - age;
}

// phys_footprint in MiB; a negative value when the kernel does not answer.
double lab_footprint_mib(void) {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) {
        return -1;
    }
    return (double)info.phys_footprint / (1024 * 1024);
}
