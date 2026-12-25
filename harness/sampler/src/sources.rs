//! What the summary takes from files that are not run lines: the arm files (which arms and twins there are, hot reload),
//! the a11y walker's verdicts, the owner's VoiceOver items and the blind rating with its key (PROTOCOL.md section 2).

use crate::error::{Error, Result};
use crate::results;
use serde::Serialize;
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

/// The automatic items of spec/a11y.md (A1 to A12).
pub const AUTOMATIC_ITEMS: usize = 12;
/// The manual items (M1 to M8).
pub const MANUAL_ITEMS: usize = 8;

/// One arm, as its arm file names it.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Arm {
    /// macos or ios.
    pub platform: String,
    /// The arm a hello twin is the floor of.
    pub hello_of: Option<String>,
    /// The hot_reload key: "none" or seconds measured by hand.
    pub hot_reload: Option<String>,
}

/// The arms by id.
pub type Arms = BTreeMap<String, Arm>;

/// A top-level `key = value` of a plain TOML text, without quotes and comment (the arm files, spec/arm-toml.md).
fn top_level(text: &str, key: &str) -> Option<String> {
    for line in text.lines() {
        if line.starts_with('[') {
            break;
        }
        let Some(rest) = line.strip_prefix(key) else {
            continue;
        };
        let Some(v) = rest.trim_start().strip_prefix('=') else {
            continue;
        };
        let v = v.trim();
        return Some(match v.strip_prefix('"') {
            Some(q) => q.split('"').next().unwrap_or_default().to_string(),
            None => v.split('#').next().unwrap_or_default().trim().to_string(),
        });
    }
    None
}

fn arm_files(dir: &Path, depth: usize, out: &mut Vec<PathBuf>) -> Result<()> {
    for e in std::fs::read_dir(dir)? {
        let e = e?;
        let name = e.file_name().to_string_lossy().into_owned();
        if e.file_type()?.is_dir() {
            if depth < 2 {
                arm_files(&e.path(), depth + 1, out)?;
            }
        } else if depth > 0 && name.starts_with("arm") && name.ends_with(".toml") {
            out.push(e.path());
        }
    }
    Ok(())
}

/// Read `<arms>/<dir>[/<sub>]/arm*.toml`; refuses when there is none, since no cell could then be named as missing.
pub fn read_arms(dir: &Path) -> Result<Arms> {
    let mut files = Vec::new();
    if dir.is_dir() {
        arm_files(dir, 0, &mut files)?;
    }
    files.sort();
    let mut arms = Arms::new();
    for f in files {
        let text = std::fs::read_to_string(&f)?;
        let Some(id) = top_level(&text, "id") else {
            continue;
        };
        arms.insert(
            id,
            Arm {
                platform: top_level(&text, "platform").unwrap_or_default(),
                hello_of: top_level(&text, "hello_of"),
                hot_reload: top_level(&text, "hot_reload"),
            },
        );
    }
    if arms.is_empty() {
        return Err(Error::refused(format!("no arm files in {}", dir.display())));
    }
    Ok(arms)
}

fn read_value(path: &Path) -> Result<Option<Value>> {
    if !path.exists() {
        return Ok(None);
    }
    serde_json::from_str(&std::fs::read_to_string(path)?)
        .map(Some)
        .map_err(|e| Error::refused(format!("{}: {e}", path.display())))
}

/// Verdicts of one half of the VoiceOver list.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize)]
pub struct Verdicts {
    /// Items that pass.
    pub pass: usize,
    /// Items that fail.
    pub fail: usize,
    /// Items with nothing to judge.
    pub na: usize,
}

impl Verdicts {
    /// Items with a verdict.
    pub fn judged(self) -> usize {
        self.pass + self.fail + self.na
    }

    fn add(&mut self, verdict: &str) {
        match verdict {
            "pass" => self.pass += 1,
            "fail" => self.fail += 1,
            "n/a" => self.na += 1,
            _ => {}
        }
    }

    /// The verdicts of a recorded run's samples: 1 pass, 0 fail, -1 n/a (`labdrive a11y`).
    pub fn from_samples(samples: &[f64]) -> Self {
        let mut v = Self::default();
        for s in samples {
            v.add(if *s > 0.0 {
                "pass"
            } else if *s < 0.0 {
                "n/a"
            } else {
                "fail"
            });
        }
        v
    }
}

/// The verdicts of `<campaign>/<lane>/a11y/<arm>.json`, the walker's a11y.json; `None` when there is no file.
pub fn a11y_file(campaign: &Path, lane: &str, arm: &str) -> Result<Option<Verdicts>> {
    let path = campaign.join(lane).join("a11y").join(format!("{arm}.json"));
    let Some(v) = read_value(&path)? else {
        return Ok(None);
    };
    let items = v
        .as_array()
        .ok_or_else(|| Error::refused(format!("{}: not a list of verdicts", path.display())))?;
    let mut out = Verdicts::default();
    for i in items {
        out.add(i["result"].as_str().unwrap_or_default());
    }
    Ok(Some(out))
}

/// The owner's manual items by arm, from `<campaign>/rating/voiceover.json`.
pub fn manual_voiceover(campaign: &Path) -> Result<BTreeMap<String, Verdicts>> {
    let mut out = BTreeMap::new();
    let Some(v) = read_value(&campaign.join("rating/voiceover.json"))? else {
        return Ok(out);
    };
    for a in v["arms"].as_array().into_iter().flatten() {
        let mut verdicts = Verdicts::default();
        for i in a["items"].as_array().into_iter().flatten() {
            verdicts.add(i["verdict"].as_str().unwrap_or_default());
        }
        out.insert(a["arm"].as_str().unwrap_or_default().to_string(), verdicts);
    }
    Ok(out)
}

/// How often a repeated pair got the same answer.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize)]
pub struct Agreement {
    /// Repeats with the same winner (or tie) as the first time.
    pub same: usize,
    /// Repeats answered both times.
    pub total: usize,
}

/// The blind rating of a campaign.
#[derive(Debug, Default, PartialEq)]
pub struct Rating {
    /// Per arm: criterion to (wins, ties, losses), repeats not counted.
    pub arms: BTreeMap<String, BTreeMap<String, [usize; 3]>>,
    /// Per criterion, over the repeated pairs.
    pub agreement: BTreeMap<String, Agreement>,
}

impl Rating {
    /// The detail of one arm's cell.
    pub fn detail(&self, arm: &str) -> Option<Value> {
        let by = self.arms.get(arm)?;
        let count = |i: usize| -> BTreeMap<&str, usize> {
            by.iter().map(|(c, n)| (c.as_str(), n[i])).collect()
        };
        Some(json!({"wins": count(0), "ties": count(1), "losses": count(2)}))
    }
}

/// The image that won a criterion of one rated pair; "tie" for a tie, `None` when unanswered.
fn winner<'a>(pair: &'a Value, answer: &str) -> Option<&'a str> {
    match answer {
        "A" => pair["left"].as_str(),
        "B" => pair["right"].as_str(),
        "tie" => Some("tie"),
        _ => None,
    }
}

/// Count `<campaign>/rating/ratings.json` against `rating-key.json`; `None` when either is missing. Refuses ratings of a set
/// the key does not describe.
pub fn blind_rating(campaign: &Path) -> Result<Option<Rating>> {
    let dir = campaign.join("rating");
    let (Some(ratings), Some(key)) = (
        read_value(&dir.join("ratings.json"))?,
        read_value(&dir.join("rating-key.json"))?,
    ) else {
        return Ok(None);
    };
    let other_set = |why: String| {
        Error::refused(format!(
            "{}: ratings.json is not of the set of rating-key.json: {why}",
            dir.display()
        ))
    };
    let by_id = |v: &Value| -> BTreeMap<String, Value> {
        v["pairs"]
            .as_array()
            .into_iter()
            .flatten()
            .map(|p| (p["id"].as_str().unwrap_or_default().to_string(), p.clone()))
            .collect()
    };
    let (rated, keyed) = (by_id(&ratings), by_id(&key));
    let mut out = Rating::default();
    for (id, pair) in &rated {
        let Some(k) = keyed.get(id) else {
            return Err(other_set(format!("pair {id} is not in the key")));
        };
        if k["left"] != pair["left"] || k["right"] != pair["right"] {
            return Err(other_set(format!("pair {id} shows other images")));
        }
        let arm_of = |side: &str| -> Result<String> {
            let image = k[side].as_str().unwrap_or_default();
            key["images"][image]["arm"]
                .as_str()
                .map(str::to_string)
                .ok_or_else(|| other_set(format!("image {image} has no arm")))
        };
        let (left, right) = (arm_of("left")?, arm_of("right")?);
        for (criterion, answer) in pair["answers"].as_object().into_iter().flatten() {
            let answer = answer.as_str().unwrap_or_default();
            let Some(won) = winner(pair, answer) else {
                continue;
            };
            if let Some(first) = k["repeat"].as_str() {
                let before = rated
                    .get(first)
                    .and_then(|p| winner(p, p["answers"][criterion].as_str().unwrap_or_default()));
                if let Some(before) = before {
                    let a = out.agreement.entry(criterion.clone()).or_default();
                    a.total += 1;
                    a.same += usize::from(before == won);
                }
                continue;
            }
            let (l, r) = match answer {
                "A" => (0, 2),
                "B" => (2, 0),
                _ => (1, 1),
            };
            for (arm, at) in [(&left, l), (&right, r)] {
                out.arms
                    .entry(arm.clone())
                    .or_default()
                    .entry(criterion.clone())
                    .or_default()[at] += 1;
            }
        }
    }
    Ok(Some(out))
}

/// The arms directory of a results directory: its own `arms`, else the one beside it (`results/` beside `arms/`).
pub fn arms_dir(results_dir: &Path) -> PathBuf {
    let own = results_dir.join("arms");
    if own.is_dir() {
        return own;
    }
    results_dir.parent().unwrap_or(Path::new("")).join("arms")
}

/// The lane directories of a campaign that exist.
pub fn lanes(campaign: &Path) -> Result<Vec<String>> {
    Ok(results::subdirs(campaign)?
        .into_iter()
        .filter(|l| crate::kpi::LANES.contains(&l.as_str()))
        .collect())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn top_level_reads_strings_numbers_and_stops_at_a_table() {
        let t = "id = \"a-mac\" # c\nhot_reload = 1.5 # s\n[x]\nplatform = \"ios\"\n";
        assert_eq!(top_level(t, "id").as_deref(), Some("a-mac"));
        assert_eq!(top_level(t, "hot_reload").as_deref(), Some("1.5"));
        assert_eq!(top_level(t, "platform"), None);
    }

    #[test]
    fn samples_of_a_walk_are_verdicts() {
        let v = Verdicts::from_samples(&[1.0, 1.0, 0.0, -1.0]);
        assert_eq!((v.pass, v.fail, v.na, v.judged()), (2, 1, 1, 4));
    }
}
