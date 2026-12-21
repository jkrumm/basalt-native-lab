//! The process family a measurement sums over (PROTOCOL.md section 2, idle CPU and memory).

use crate::error::{Error, Result};
use crate::sys::Proc;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};

/// Which processes belong to the arm under test.
#[derive(Clone, Copy, Debug, PartialEq, Eq, clap::ValueEnum)]
pub enum Family {
    /// The pid alone.
    Single,
    /// The pid and every descendant (the CEF child tree).
    Cef,
    /// The pid plus the WebKit WebContent and Networking processes that are new since a baseline listing.
    Wry,
}

/// Process names of the WKWebView helpers that count for a wry arm.
const WEBKIT_HELPERS: [&str; 2] = ["com.apple.WebKit.WebContent", "com.apple.WebKit.Networking"];

/// True for a WebKit WebContent or Networking process.
pub fn is_webkit_helper(name: &str) -> bool {
    WEBKIT_HELPERS.iter().any(|h| name.contains(h))
}

/// The WebKit helpers that existed before the arm launched, by (pid, start): a reused pid has another start time.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Baseline {
    /// (pid, start seconds) of each helper listed.
    pub helpers: Vec<(i32, u64)>,
}

impl Baseline {
    /// The helpers among `procs`.
    pub fn take(procs: &[Proc]) -> Self {
        let mut helpers: Vec<_> = procs
            .iter()
            .filter(|p| is_webkit_helper(&p.name))
            .map(|p| (p.pid, p.start))
            .collect();
        helpers.sort_unstable();
        Self { helpers }
    }

    /// Read a baseline file.
    pub fn read(path: &std::path::Path) -> Result<Self> {
        let text = std::fs::read_to_string(path)
            .map_err(|e| Error::usage(format!("baseline {}: {e}", path.display())))?;
        serde_json::from_str(&text)
            .map_err(|e| Error::usage(format!("baseline {}: {e}", path.display())))
    }
}

/// The pids of the family, root first.
pub fn select(family: Family, root: i32, procs: &[Proc], baseline: &Baseline) -> Vec<i32> {
    let mut pids = vec![root];
    match family {
        Family::Single => {}
        Family::Cef => {
            let mut kids: HashMap<i32, Vec<i32>> = HashMap::new();
            for p in procs {
                kids.entry(p.ppid).or_default().push(p.pid);
            }
            let mut seen: HashSet<i32> = HashSet::from([root]);
            let mut queue = vec![root];
            while let Some(pid) = queue.pop() {
                for kid in kids.get(&pid).into_iter().flatten() {
                    if seen.insert(*kid) {
                        pids.push(*kid);
                        queue.push(*kid);
                    }
                }
            }
        }
        Family::Wry => {
            let before: HashSet<(i32, u64)> = baseline.helpers.iter().copied().collect();
            let mut new: Vec<i32> = procs
                .iter()
                .filter(|p| {
                    p.pid != root
                        && is_webkit_helper(&p.name)
                        && !before.contains(&(p.pid, p.start))
                })
                .map(|p| p.pid)
                .collect();
            new.sort_unstable();
            pids.extend(new);
        }
    }
    pids
}

#[cfg(test)]
mod tests {
    use super::*;

    fn p(pid: i32, ppid: i32, start: u64, name: &str) -> Proc {
        Proc {
            pid,
            ppid,
            start,
            name: name.to_string(),
        }
    }

    fn tree() -> Vec<Proc> {
        vec![
            p(1, 0, 1, "launchd"),
            p(100, 1, 10, "arm"),
            p(101, 100, 11, "arm Helper (GPU)"),
            p(102, 100, 11, "arm Helper (Renderer)"),
            p(103, 102, 12, "arm Helper (Utility)"),
            p(200, 1, 5, "other"),
            p(300, 1, 5, "com.apple.WebKit.WebContent"),
            p(301, 1, 20, "com.apple.WebKit.WebContent"),
            p(302, 1, 20, "com.apple.WebKit.Networking"),
            p(303, 1, 20, "com.apple.WebKit.GPU"),
        ]
    }

    #[test]
    fn single_is_the_pid() {
        assert_eq!(
            select(Family::Single, 100, &tree(), &Baseline::default()),
            vec![100]
        );
    }

    #[test]
    fn cef_is_the_tree() {
        let mut got = select(Family::Cef, 100, &tree(), &Baseline::default());
        got.sort_unstable();
        assert_eq!(got, vec![100, 101, 102, 103]);
    }

    #[test]
    fn wry_is_new_helpers_since_the_baseline() {
        let before = Baseline::take(&tree()[..7]); // only pid 300 existed
        assert_eq!(before.helpers, vec![(300, 5)]);
        assert_eq!(
            select(Family::Wry, 100, &tree(), &before),
            vec![100, 301, 302]
        );
    }

    #[test]
    fn wry_counts_a_reused_pid_with_a_new_start() {
        let before = Baseline {
            helpers: vec![(301, 7)],
        };
        assert_eq!(
            select(Family::Wry, 100, &tree(), &before),
            vec![100, 300, 301, 302]
        );
    }

    #[test]
    fn baseline_round_trips() {
        let b = Baseline::take(&tree());
        let s = serde_json::to_string(&b).unwrap();
        assert_eq!(serde_json::from_str::<Baseline>(&s).unwrap(), b);
    }
}
