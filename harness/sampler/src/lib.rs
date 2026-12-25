//! The Basalt Lab's external sampler: process-family footprint and CPU sampling, run gates, env.json, the results files and
//! the campaign summary (docs/PROTOCOL.md sections 2, 3 and 7). Definitions are the protocol's; this crate only counts.
//!
//! macOS only: the sampler reads `proc_pid_rusage` and the mach clock. The pure parts (statistics, comparison, parsing,
//! summary) have no platform code.

pub mod compare;
pub mod control;
pub mod env;
pub mod error;
pub mod family;
pub mod gates;
pub mod kpi;
pub mod pack;
pub mod parse;
pub mod results;
pub mod sources;
pub mod stats;
pub mod summary;
pub mod sys;
pub mod watch;
