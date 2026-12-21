import Darwin

private let timebase: mach_timebase_info_data_t = {
    var tb = mach_timebase_info_data_t()
    mach_timebase_info(&tb)
    return tb
}()

/// mach_continuous_time in ms, the one clock of docs/PROTOCOL.md section 2.
func nowMs() -> Double {
    Double(mach_continuous_time()) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000
}
