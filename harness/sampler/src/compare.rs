//! A comparison of two arms on one KPI in one lane (PROTOCOL.md section 3): "no call" when the bootstrap intervals overlap
//! or the gap is under 10 %.
//!
//! The gap is |a - b| / max(|a|, |b|) of the two medians, in percent: finite, symmetric, 0 to 100, and it reads "the better
//! one is this much below (or above) the other".

use crate::stats::Stats;

/// A gap under this many percent is no call.
pub const NO_CALL_GAP_PCT: f64 = 10.0;

/// The outcome of one comparison.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Decision {
    /// The gap between the medians, percent of the larger.
    pub gap_pct: f64,
    /// "A", "B" or "no call".
    pub call: &'static str,
}

/// Compare arm A with arm B. Both cells must be `ok`.
pub fn decide(a: &Stats, b: &Stats, higher_is_better: bool) -> Decision {
    let top = a.median.abs().max(b.median.abs());
    let gap_pct = if top == 0.0 {
        0.0
    } else {
        100.0 * (a.median - b.median).abs() / top
    };
    let overlap = a.ci_low <= b.ci_high && b.ci_low <= a.ci_high;
    let call = if overlap || gap_pct < NO_CALL_GAP_PCT {
        "no call"
    } else if (a.median > b.median) == higher_is_better {
        "A"
    } else {
        "B"
    };
    Decision { gap_pct, call }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn st(median: f64, lo: f64, hi: f64) -> Stats {
        Stats {
            n: 10,
            median,
            iqr: 1.0,
            p95: hi,
            ci_low: lo,
            ci_high: hi,
        }
    }

    #[test]
    fn overlapping_intervals_are_no_call_even_with_a_big_gap() {
        let d = decide(&st(100.0, 80.0, 120.0), &st(50.0, 40.0, 85.0), false);
        assert_eq!(d.call, "no call");
        assert!(d.gap_pct >= 50.0);
    }

    #[test]
    fn nine_percent_gap_is_no_call() {
        let d = decide(&st(100.0, 99.0, 101.0), &st(91.0, 90.0, 92.0), false);
        assert!((d.gap_pct - 9.0).abs() < 1e-9);
        assert_eq!(d.call, "no call");
    }

    #[test]
    fn twelve_percent_gap_with_disjoint_intervals_is_a_call() {
        let d = decide(&st(100.0, 99.0, 101.0), &st(88.0, 87.0, 89.0), false);
        assert!((d.gap_pct - 12.0).abs() < 1e-9);
        assert_eq!(d.call, "B"); // lower is better
    }

    #[test]
    fn direction_follows_the_kpi() {
        let a = st(100.0, 99.0, 101.0);
        let b = st(80.0, 79.0, 81.0);
        assert_eq!(decide(&a, &b, true).call, "A");
        assert_eq!(decide(&a, &b, false).call, "B");
        assert_eq!(decide(&b, &a, false).call, "A");
    }

    #[test]
    fn exactly_ten_percent_is_a_call() {
        assert_eq!(
            decide(&st(100.0, 99.0, 101.0), &st(90.0, 89.0, 91.0), false).call,
            "B"
        );
    }

    #[test]
    fn touching_intervals_overlap() {
        assert_eq!(
            decide(&st(100.0, 90.0, 110.0), &st(70.0, 60.0, 90.0), false).call,
            "no call"
        );
    }

    #[test]
    fn zero_medians_do_not_divide() {
        let d = decide(&st(0.0, 0.0, 0.0), &st(0.0, 0.0, 0.0), false);
        assert_eq!(d.call, "no call");
        let d = decide(&st(0.0, 0.0, 0.0), &st(5.0, 4.0, 6.0), false);
        assert_eq!((d.gap_pct, d.call), (100.0, "A"));
    }
}
