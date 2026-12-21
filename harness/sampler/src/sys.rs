//! The only module with `unsafe`: `proc_pid_rusage`, the process list and the mach clock. Every function is a safe wrapper.
#![allow(unsafe_code)]

use std::ffi::c_void;
use std::sync::OnceLock;

/// `mach_timebase_info_data_t`, declared here because the libc crate's copy is deprecated in favour of a crate we do not need.
#[repr(C)]
struct TimebaseInfo {
    numer: u32,
    denom: u32,
}

unsafe extern "C" {
    safe fn mach_continuous_time() -> u64;
    fn mach_timebase_info(info: *mut TimebaseInfo) -> i32;
}

/// One process of the list.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Proc {
    /// Process id.
    pub pid: i32,
    /// Parent process id.
    pub ppid: i32,
    /// Start time, seconds since the epoch: with the pid it names one process (pids are reused).
    pub start: u64,
    /// Process name (`proc_name`, up to 32 characters).
    pub name: String,
}

/// Footprint and cumulative CPU time of one process.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Usage {
    /// `ri_phys_footprint`, bytes.
    pub footprint_bytes: u64,
    /// `ri_user_time + ri_system_time`, nanoseconds.
    pub cpu_ns: u64,
}

/// (numer, denom) converting mach time units to nanoseconds.
fn timebase() -> (u64, u64) {
    static TB: OnceLock<(u64, u64)> = OnceLock::new();
    *TB.get_or_init(|| {
        let mut info = TimebaseInfo { numer: 0, denom: 0 };
        // SAFETY: `info` is a valid, writable mach_timebase_info_data_t for the call.
        let rc = unsafe { mach_timebase_info(&mut info) };
        if rc != 0 || info.denom == 0 {
            (1, 1)
        } else {
            (u64::from(info.numer), u64::from(info.denom))
        }
    })
}

fn mach_to_ns(t: u64) -> u64 {
    let (numer, denom) = timebase();
    (u128::from(t) * u128::from(numer) / u128::from(denom)) as u64
}

/// `mach_continuous_time` in milliseconds: the one clock of the protocol (it keeps running through sleep).
pub fn continuous_ms() -> f64 {
    mach_to_ns(mach_continuous_time()) as f64 / 1e6
}

/// Footprint and CPU time of `pid`; `None` when it is gone or not ours to read.
pub fn usage(pid: i32) -> Option<Usage> {
    // SAFETY: rusage_info_v4 is plain integers and a byte array, so all-zero is a valid value.
    let mut info: libc::rusage_info_v4 = unsafe { std::mem::zeroed() };
    // SAFETY: the buffer is a writable rusage_info_v4, the struct the RUSAGE_INFO_V4 flavor fills; libc declares the
    // out parameter as a pointer to the opaque rusage_info_t, which the kernel treats as the start of that buffer.
    let rc = unsafe {
        libc::proc_pid_rusage(
            pid,
            libc::RUSAGE_INFO_V4,
            (&raw mut info).cast::<libc::rusage_info_t>(),
        )
    };
    (rc == 0).then(|| Usage {
        footprint_bytes: info.ri_phys_footprint,
        cpu_ns: mach_to_ns(info.ri_user_time.saturating_add(info.ri_system_time)),
    })
}

fn name_of(pid: i32) -> String {
    let mut buf = [0u8; 128];
    // SAFETY: the buffer is writable for its stated length.
    let n = unsafe { libc::proc_name(pid, buf.as_mut_ptr().cast::<c_void>(), buf.len() as u32) };
    let n = usize::try_from(n).unwrap_or(0).min(buf.len());
    String::from_utf8_lossy(&buf[..n]).into_owned()
}

/// The process `pid`, or `None` when it does not exist.
pub fn proc_info(pid: i32) -> Option<Proc> {
    // SAFETY: proc_bsdinfo is plain integers and char arrays, so all-zero is a valid value.
    let mut info: libc::proc_bsdinfo = unsafe { std::mem::zeroed() };
    let size = std::mem::size_of::<libc::proc_bsdinfo>() as libc::c_int;
    // SAFETY: the buffer is a writable proc_bsdinfo of `size` bytes, the struct PROC_PIDTBSDINFO fills.
    let rc = unsafe {
        libc::proc_pidinfo(
            pid,
            libc::PROC_PIDTBSDINFO,
            0,
            (&raw mut info).cast::<c_void>(),
            size,
        )
    };
    (rc == size).then(|| Proc {
        pid,
        ppid: info.pbi_ppid as i32,
        start: info.pbi_start_tvsec,
        name: name_of(pid),
    })
}

/// Every process the caller can see.
pub fn processes() -> Vec<Proc> {
    // SAFETY: a null buffer of size 0 asks only for the count.
    let count = unsafe { libc::proc_listallpids(std::ptr::null_mut(), 0) };
    let Ok(count) = usize::try_from(count) else {
        return Vec::new();
    };
    let mut pids = vec![0i32; count + 256];
    let bytes = (pids.len() * std::mem::size_of::<i32>()) as libc::c_int;
    // SAFETY: the buffer is writable for `bytes` bytes.
    let got = unsafe { libc::proc_listallpids(pids.as_mut_ptr().cast::<c_void>(), bytes) };
    let got = usize::try_from(got).unwrap_or(0).min(pids.len());
    pids[..got]
        .iter()
        .filter(|p| **p > 0)
        .filter_map(|p| proc_info(*p))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn own_process_is_readable() {
        let me = std::process::id() as i32;
        let u = usage(me).expect("own usage");
        assert!(u.footprint_bytes > 0);
        let p = proc_info(me).expect("own info");
        assert_eq!(p.pid, me);
        assert!(!p.name.is_empty());
        assert!(processes().iter().any(|p| p.pid == me));
    }

    #[test]
    fn clock_moves_forward() {
        let a = continuous_ms();
        std::thread::sleep(std::time::Duration::from_millis(20));
        assert!(continuous_ms() - a >= 19.0);
    }

    #[test]
    fn gone_pid_has_no_usage() {
        assert!(usage(0x7fff_fff0).is_none());
    }
}
