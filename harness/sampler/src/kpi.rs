//! The KPI ids and what the pipeline needs to know about each: which way is better, how many runs make a cell, how one
//! run's samples become its value, whether the agent lane ranks it, and the control that guards it.

use crate::control::ControlKind;

/// How one run's samples reduce to the run's value.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RunRule {
    /// The median of the run's samples (a single sample is its own median).
    Median,
    /// The 95th percentile of the run's samples (scroll: p95 of the frame intervals).
    P95,
}

/// One KPI.
#[derive(Debug)]
pub struct Kpi {
    /// The id in files and summaries.
    pub id: &'static str,
    /// True when a larger number is better (testability, VoiceOver items, blind rating).
    pub higher_is_better: bool,
    /// Runs a cell needs before it is more than "pending" (PROTOCOL.md section 3, Repeats; the first 2 launches are dropped).
    pub min_runs: usize,
    /// Reduction of one run's samples.
    pub rule: RunRule,
    /// A runtime KPI: the agent lane keeps it as a regression guard only (PROTOCOL.md section 1).
    pub runtime: bool,
    /// The control whose failure makes the cell "not comparable".
    pub control: Option<ControlKind>,
}

const fn kpi(
    id: &'static str,
    min_runs: usize,
    runtime: bool,
    control: Option<ControlKind>,
) -> Kpi {
    Kpi {
        id,
        higher_is_better: false,
        min_runs,
        rule: RunRule::Median,
        runtime,
        control,
    }
}

const fn better_high(mut k: Kpi) -> Kpi {
    k.higher_is_better = true;
    k
}

/// Every KPI id, in the protocol's order.
pub const KPIS: [Kpi; 19] = [
    kpi("cold-start", 18, true, None),
    kpi("warm-start", 18, true, None),
    kpi("tti", 18, true, None),
    kpi("idle-cpu", 5, true, None),
    kpi("idle-mem", 5, true, Some(ControlKind::Ballast)),
    kpi("mem-10k", 5, true, Some(ControlKind::Ballast)),
    kpi("mem-retained", 5, true, Some(ControlKind::Ballast)),
    Kpi {
        rule: RunRule::P95,
        ..kpi("scroll-p95", 10, true, Some(ControlKind::Stall))
    },
    kpi("hitch-ratio", 10, true, Some(ControlKind::Stall)),
    kpi("key-to-screen", 10, true, Some(ControlKind::InputDelay)),
    kpi("bundle-size", 1, false, None),
    kpi("build-clean", 1, false, None),
    kpi("build-incremental", 1, false, None),
    kpi("loc", 1, false, None),
    kpi("hot-reload", 1, false, None),
    better_high(kpi("testability", 1, false, None)),
    better_high(kpi("voiceover", 1, false, None)),
    kpi("change-cost", 1, false, None),
    better_high(kpi("blind-rating", 1, false, None)),
];

/// The KPI with this id.
pub fn find(id: &str) -> Option<&'static Kpi> {
    KPIS.iter().find(|k| k.id == id)
}

/// The lanes of PROTOCOL.md section 1.
pub const LANES: [&str; 3] = ["agent", "owner", "phone"];

/// The statuses a cell can have.
pub const STATUSES: [&str; 5] = ["ok", "not run", "not comparable", "pending", "blocked"];

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ids_are_the_nineteen_of_the_row() {
        let ids: Vec<_> = KPIS.iter().map(|k| k.id).collect();
        assert_eq!(
            ids.join(" "),
            "cold-start warm-start tti idle-cpu idle-mem mem-10k mem-retained scroll-p95 hitch-ratio key-to-screen bundle-size build-clean build-incremental loc hot-reload testability voiceover change-cost blind-rating"
        );
    }

    #[test]
    fn lookup() {
        assert_eq!(find("scroll-p95").map(|k| k.rule), Some(RunRule::P95));
        assert!(find("testability").is_some_and(|k| k.higher_is_better));
        assert!(find("nope").is_none());
    }
}
