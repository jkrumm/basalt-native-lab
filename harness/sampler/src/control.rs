//! The positive controls of PROTOCOL.md section 3: per arm and lane, each campaign. A failed control marks the KPIs it
//! guards "not comparable" for that arm and lane.

use serde::{Deserialize, Serialize};

/// The three controls.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ControlKind {
    /// The core blocks the UI thread's next frame 40 ms every 60 frames; the instrument must count those within 10 %.
    Stall,
    /// The core allocates and touches 200 MB; footprint must rise 200 MB +/- 10 %.
    Ballast,
    /// The port delays its reaction 50 ms; key-to-screen must rise 50 ms +/- 5 ms.
    InputDelay,
}

impl ControlKind {
    /// Every control.
    pub const ALL: [ControlKind; 3] = [Self::Stall, Self::Ballast, Self::InputDelay];

    /// The id used in files and on the command line.
    pub fn id(self) -> &'static str {
        match self {
            Self::Stall => "stall",
            Self::Ballast => "ballast",
            Self::InputDelay => "input-delay",
        }
    }

    /// Parse an id.
    pub fn parse(s: &str) -> Option<Self> {
        Self::ALL.into_iter().find(|k| k.id() == s)
    }
}

/// One control's outcome, as stored in `controls.jsonl`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Verdict {
    /// Control id.
    pub control: String,
    /// Whether the instrument passed.
    pub pass: bool,
    /// What the instrument read (hitches counted, MiB risen, ms risen).
    pub observed: f64,
    /// What the control forced.
    pub expected: f64,
    /// The allowed absolute deviation.
    pub tolerance: f64,
    /// Unit of observed, expected and tolerance.
    pub unit: String,
}

fn verdict(kind: ControlKind, observed: f64, expected: f64, tolerance: f64, unit: &str) -> Verdict {
    Verdict {
        control: kind.id().to_string(),
        pass: (observed - expected).abs() <= tolerance + 1e-9,
        observed,
        expected,
        tolerance,
        unit: unit.to_string(),
    }
}

/// Stall: hitches the instrument counted against the stalls the core forced; within 10 % of them.
pub fn stall(forced: f64, counted: f64) -> Verdict {
    verdict(ControlKind::Stall, counted, forced, forced * 0.1, "hitches")
}

/// Ballast: footprint rise after the 200 MB ballast, MiB; 200 +/- 10 %.
pub fn ballast(baseline_mib: f64, loaded_mib: f64) -> Verdict {
    verdict(
        ControlKind::Ballast,
        loaded_mib - baseline_mib,
        200.0,
        20.0,
        "MiB",
    )
}

/// Input delay: key-to-screen rise with the 50 ms delay, ms; 50 +/- 5.
pub fn input_delay(baseline_ms: f64, delayed_ms: f64) -> Verdict {
    verdict(
        ControlKind::InputDelay,
        delayed_ms - baseline_ms,
        50.0,
        5.0,
        "ms",
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ballast_bounds() {
        assert!(ballast(100.0, 300.0).pass);
        assert!(ballast(100.0, 280.0).pass);
        assert!(ballast(100.0, 320.0).pass);
        assert!(!ballast(100.0, 279.0).pass);
        assert!(!ballast(100.0, 321.0).pass);
    }

    #[test]
    fn stall_within_ten_percent() {
        assert!(stall(50.0, 55.0).pass);
        assert!(stall(50.0, 45.0).pass);
        assert!(!stall(50.0, 56.0).pass);
        assert!(!stall(50.0, 44.0).pass);
    }

    #[test]
    fn input_delay_within_five_ms() {
        assert!(input_delay(20.0, 75.0).pass);
        assert!(input_delay(20.0, 65.0).pass);
        assert!(!input_delay(20.0, 75.5).pass);
        assert!(!input_delay(20.0, 64.0).pass);
    }

    #[test]
    fn ids_round_trip() {
        for k in ControlKind::ALL {
            assert_eq!(ControlKind::parse(k.id()), Some(k));
        }
        assert_eq!(ControlKind::parse("x"), None);
    }
}
