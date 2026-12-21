//! Statistics over runs, never over pooled frames (PROTOCOL.md section 3): median, IQR, p95 and a bootstrap 95 % interval.
//!
//! Quantiles are linear interpolation between order statistics (R type 7, the numpy default): the position of quantile q
//! over n sorted values is q * (n - 1). The interval is the percentile bootstrap of the median: 10,000 resamples of the
//! runs with replacement, a fixed seed, the 2.5 % and 97.5 % quantiles of the resampled medians.

/// Number of bootstrap resamples.
pub const BOOTSTRAP_RESAMPLES: usize = 10_000;
/// Seed of the bootstrap: fixed, so a summary is reproducible byte for byte.
pub const BOOTSTRAP_SEED: u64 = 0x0BA5_A171_AB5E_ED01;

/// Median, spread and interval of one cell's runs.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Stats {
    /// Number of runs.
    pub n: usize,
    /// Median over runs.
    pub median: f64,
    /// Interquartile range over runs (Q3 - Q1).
    pub iqr: f64,
    /// 95th percentile over runs.
    pub p95: f64,
    /// Lower end of the bootstrap 95 % interval of the median.
    pub ci_low: f64,
    /// Upper end of the bootstrap 95 % interval of the median.
    pub ci_high: f64,
}

/// SplitMix64: a small, fixed generator with no dependency.
struct SplitMix64(u64);

impl SplitMix64 {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    /// Uniform index in 0..n (multiply-shift, no modulo bias worth the name for n this small).
    fn below(&mut self, n: usize) -> usize {
        ((u128::from(self.next()) * n as u128) >> 64) as usize
    }
}

/// Quantile q (0..=1) of an ascending slice, linear interpolation. Panics on an empty slice.
pub fn quantile_sorted(sorted: &[f64], q: f64) -> f64 {
    let n = sorted.len();
    if n == 1 {
        return sorted[0];
    }
    let pos = q.clamp(0.0, 1.0) * (n - 1) as f64;
    let lo = pos.floor() as usize;
    let hi = pos.ceil() as usize;
    sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo as f64)
}

fn sort(values: &[f64]) -> Vec<f64> {
    let mut v = values.to_vec();
    v.sort_by(f64::total_cmp);
    v
}

/// Median of the values; `None` when empty.
pub fn median(values: &[f64]) -> Option<f64> {
    (!values.is_empty()).then(|| quantile_sorted(&sort(values), 0.5))
}

/// 95th percentile of the values; `None` when empty.
pub fn p95(values: &[f64]) -> Option<f64> {
    (!values.is_empty()).then(|| quantile_sorted(&sort(values), 0.95))
}

/// Percentile bootstrap of the median: (low, high) of the 95 % interval. Panics on an empty slice.
pub fn bootstrap_median_ci(values: &[f64], resamples: usize, seed: u64) -> (f64, f64) {
    let n = values.len();
    let base = sort(values);
    if n == 1 {
        return (base[0], base[0]);
    }
    let mut rng = SplitMix64(seed);
    let mut draw = vec![0.0; n];
    let mut medians = Vec::with_capacity(resamples);
    for _ in 0..resamples {
        for slot in draw.iter_mut() {
            *slot = base[rng.below(n)];
        }
        draw.sort_by(f64::total_cmp);
        medians.push(quantile_sorted(&draw, 0.5));
    }
    medians.sort_by(f64::total_cmp);
    (
        quantile_sorted(&medians, 0.025),
        quantile_sorted(&medians, 0.975),
    )
}

/// All statistics of a cell's runs; `None` when there is no run.
pub fn describe(values: &[f64]) -> Option<Stats> {
    if values.is_empty() {
        return None;
    }
    let s = sort(values);
    let (ci_low, ci_high) = bootstrap_median_ci(values, BOOTSTRAP_RESAMPLES, BOOTSTRAP_SEED);
    Some(Stats {
        n: s.len(),
        median: quantile_sorted(&s, 0.5),
        iqr: quantile_sorted(&s, 0.75) - quantile_sorted(&s, 0.25),
        p95: quantile_sorted(&s, 0.95),
        ci_low,
        ci_high,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn close(a: f64, b: f64) -> bool {
        (a - b).abs() < 1e-9
    }

    #[test]
    fn three_runs_known_median_iqr_p95() {
        let s = describe(&[30.0, 10.0, 20.0]).unwrap();
        assert_eq!(s.n, 3);
        assert!(close(s.median, 20.0));
        assert!(close(s.iqr, 10.0)); // Q1 15, Q3 25
        assert!(close(s.p95, 29.0)); // position 1.9 of 0..2
    }

    #[test]
    fn three_runs_close_together() {
        let s = describe(&[102.0, 98.0, 100.0]).unwrap();
        assert!(close(s.median, 100.0));
        assert!(close(s.iqr, 2.0));
        assert!(close(s.p95, 101.8));
    }

    #[test]
    fn even_count_interpolates() {
        let s = describe(&[1.0, 2.0, 3.0, 4.0]).unwrap();
        assert!(close(s.median, 2.5));
        assert!(close(s.iqr, 1.5));
        assert!(close(s.p95, 3.85));
    }

    #[test]
    fn one_run_is_a_point() {
        let s = describe(&[7.0]).unwrap();
        assert!(close(s.median, 7.0) && close(s.iqr, 0.0) && close(s.p95, 7.0));
        assert!(close(s.ci_low, 7.0) && close(s.ci_high, 7.0));
    }

    #[test]
    fn empty_has_no_stats() {
        assert!(describe(&[]).is_none());
        assert!(median(&[]).is_none());
    }

    #[test]
    fn bootstrap_is_reproducible_and_bounded() {
        let v = [12.0, 15.0, 11.0, 14.0, 13.0, 16.0, 12.5];
        let a = bootstrap_median_ci(&v, BOOTSTRAP_RESAMPLES, BOOTSTRAP_SEED);
        let b = bootstrap_median_ci(&v, BOOTSTRAP_RESAMPLES, BOOTSTRAP_SEED);
        assert_eq!(a, b);
        assert!(a.0 >= 11.0 && a.1 <= 16.0 && a.0 <= a.1);
        let other = bootstrap_median_ci(&v, BOOTSTRAP_RESAMPLES, BOOTSTRAP_SEED + 1);
        assert!(other.0 >= 11.0 && other.1 <= 16.0);
    }

    #[test]
    fn bootstrap_of_three_spans_the_runs() {
        // The median of a resample of 3 is the smallest value with probability 7/27 > 2.5 %, so the interval is min..max.
        assert_eq!(
            bootstrap_median_ci(&[10.0, 20.0, 30.0], BOOTSTRAP_RESAMPLES, BOOTSTRAP_SEED),
            (10.0, 30.0)
        );
    }

    #[test]
    fn tight_runs_give_a_tight_interval() {
        let (lo, hi) = bootstrap_median_ci(
            &[
                100.0, 100.5, 99.5, 100.2, 99.8, 100.1, 99.9, 100.0, 100.3, 99.7,
            ],
            BOOTSTRAP_RESAMPLES,
            BOOTSTRAP_SEED,
        );
        assert!(hi - lo < 0.6);
    }
}
