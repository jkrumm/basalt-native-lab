import Darwin

/// mach_continuous_time in ms, the one clock of docs/PROTOCOL.md section 2.
enum Clock {
    private static let msPerTick: Double = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return Double(tb.numer) / Double(tb.denom) / 1_000_000
    }()

    static func now() -> Double { ms(ticks: mach_continuous_time()) }

    static func ms(ticks: UInt64) -> Double { Double(ticks) * msPerTick }

    /// The display's times are mach_absolute_time, which stands still while the host sleeps: moved onto the one clock.
    static func ms(absoluteTicks: UInt64) -> Double {
        ms(ticks: absoluteTicks) + ms(ticks: mach_continuous_time()) - ms(ticks: mach_absolute_time())
    }

    static func sleep(until time: Double) {
        let left = time - now()
        guard left > 0 else { return }
        mach_wait_until(mach_absolute_time() + UInt64(left / msPerTick))
    }

    static func sleep(ms: Double) { sleep(until: now() + ms) }
}
