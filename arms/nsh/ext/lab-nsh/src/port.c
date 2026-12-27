// What core/ffi/c/signpost.c does not have: the lab.stall signpost, the continuous clock, the process start time and the
// footprint (PROTOCOL.md section 4). The last three are the Rune arm's (arms/rune/app/src/lab.c).
#include <dispatch/dispatch.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <os/log.h>
#include <os/signpost.h>
#include <stdint.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>

void lab_signpost_stall(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      log = os_log_create("com.jkrumm.basaltlab", OS_LOG_CATEGORY_POINTS_OF_INTEREST);
    });
    os_signpost_event_emit(log, OS_SIGNPOST_ID_EXCLUSIVE, "lab.stall");
}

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

void lab_log_due(uint32_t count) {
    os_log(OS_LOG_DEFAULT, "lab.due-pending %u", count);
}
