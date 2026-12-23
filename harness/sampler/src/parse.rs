//! Parsers of the host commands' text output. Pure functions with fixtures in their tests.

use serde_json::Value;

/// Where the host draws its power from.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PowerSource {
    /// Mains.
    Ac,
    /// The battery.
    Battery,
    /// `pmset` said neither.
    Unknown,
}

impl PowerSource {
    /// The word in env.json.
    pub fn id(self) -> &'static str {
        match self {
            Self::Ac => "ac",
            Self::Battery => "battery",
            Self::Unknown => "unknown",
        }
    }
}

/// `pmset -g batt`: "Now drawing from 'AC Power'".
pub fn power_source(batt: &str) -> PowerSource {
    if batt.contains("'AC Power'") {
        PowerSource::Ac
    } else if batt.contains("'Battery Power'") {
        PowerSource::Battery
    } else {
        PowerSource::Unknown
    }
}

/// `pmset -g`: Low Power Mode on (`lowpowermode 1`, or `powermode 1`); `None` when the output has neither key.
pub fn low_power_mode(pmset: &str) -> Option<bool> {
    let mut found = None;
    for line in pmset.lines() {
        let mut it = line.split_whitespace();
        if let (Some(key), Some(val)) = (it.next(), it.next())
            && (key == "lowpowermode" || key == "powermode")
        {
            let on = val == "1";
            found = Some(found.unwrap_or(false) || on);
        }
    }
    found
}

/// `pmset -g therm`: `None` when nominal, else the first line that shows a warning or a limit.
///
/// Nominal is "No thermal warning level has been recorded" and no CPU limit below 100 (`CPU_Speed_Limit`,
/// `CPU_Scheduler_Limit`).
pub fn thermal_warning(therm: &str) -> Option<String> {
    for line in therm.lines() {
        let l = line.trim();
        let lower = l.to_lowercase();
        if let Some((key, val)) = l.split_once('=') {
            let key = key.trim();
            if (key == "CPU_Speed_Limit" || key == "CPU_Scheduler_Limit")
                && val.trim().parse::<f64>().is_ok_and(|v| v < 100.0)
            {
                return Some(l.to_string());
            }
        } else if lower.contains("warning level") && !lower.contains("no ") {
            return Some(l.to_string());
        }
    }
    None
}

/// One row of `top -stats pid,command,cpu`.
#[derive(Clone, Debug, PartialEq)]
pub struct TopRow {
    /// Process id.
    pub pid: i32,
    /// Command name (may contain spaces, truncated by top).
    pub command: String,
    /// Percent of one core over the sample interval.
    pub cpu: f64,
}

/// `ps -o pid=,command=` output as pid to command line.
pub fn ps_command_lines(out: &str) -> std::collections::HashMap<i32, String> {
    out.lines()
        .filter_map(|line| {
            let (pid, command) = line.trim().split_once(' ')?;
            Some((pid.parse().ok()?, command.trim().to_string()))
        })
        .collect()
}

/// The rows of the last sample block of `top -l 2 ...` (the first block is since boot, not an interval).
pub fn top_last_block(out: &str) -> Vec<TopRow> {
    let mut rows = Vec::new();
    for line in out.lines() {
        let t = line.trim();
        if t.starts_with("PID") && t.ends_with("%CPU") {
            rows.clear();
            continue;
        }
        let parts: Vec<&str> = t.split_whitespace().collect();
        if parts.len() < 3 {
            continue;
        }
        let (Ok(pid), Ok(cpu)) = (
            parts[0].parse::<i32>(),
            parts[parts.len() - 1].parse::<f64>(),
        ) else {
            continue;
        };
        rows.push(TopRow {
            pid,
            command: parts[1..parts.len() - 1].join(" "),
            cpu,
        });
    }
    rows
}

/// `sysctl -n vm.loadavg`: "{ 25.20 22.52 21.46 }".
pub fn load_avg(s: &str) -> Option<[f64; 3]> {
    let v: Vec<f64> = s
        .trim_matches(|c: char| c == '{' || c == '}' || c.is_whitespace())
        .split_whitespace()
        .filter_map(|x| x.parse().ok())
        .collect();
    (v.len() == 3).then(|| [v[0], v[1], v[2]])
}

/// `sysctl -n kern.boottime`: "{ sec = 1797240267, usec = 618488 } ..." -> the boot second.
pub fn boot_sec(s: &str) -> Option<u64> {
    let rest = s.split("sec =").nth(1)?;
    rest.split(',').next()?.trim().parse().ok()
}

/// The main display of `system_profiler SPDisplaysDataType -json`.
#[derive(Clone, Debug, PartialEq)]
pub struct Display {
    /// Looks-like resolution in points, "1920 x 1080".
    pub mode: String,
    /// Refresh rate in Hz.
    pub refresh_hz: Option<f64>,
    /// Backing scale: framebuffer pixels over points.
    pub scale: f64,
}

fn first_two_ints(s: &str) -> Option<(f64, f64)> {
    let mut nums = s
        .split(|c: char| !c.is_ascii_digit())
        .filter(|x| !x.is_empty())
        .map(|x| x.parse::<f64>());
    match (nums.next(), nums.next()) {
        (Some(Ok(w)), Some(Ok(h))) => Some((w, h)),
        _ => None,
    }
}

/// Parse the main display (else the first) out of the profiler's JSON.
pub fn display(json: &str) -> Option<Display> {
    let v: Value = serde_json::from_str(json).ok()?;
    let mut drvs: Vec<&Value> = Vec::new();
    for gpu in v.get("SPDisplaysDataType")?.as_array()? {
        if let Some(list) = gpu.get("spdisplays_ndrvs").and_then(Value::as_array) {
            drvs.extend(list);
        }
    }
    let d = drvs
        .iter()
        .find(|d| d.get("spdisplays_main").and_then(Value::as_str) == Some("spdisplays_yes"))
        .or(drvs.first())?;
    let res = ["_spdisplays_resolution", "spdisplays_resolution"]
        .iter()
        .find_map(|k| d.get(*k).and_then(Value::as_str))?;
    let (w, h) = first_two_ints(res)?;
    let refresh_hz = res
        .split('@')
        .nth(1)
        .and_then(|r| r.trim().trim_end_matches("Hz").trim().parse::<f64>().ok());
    let scale = d
        .get("_spdisplays_pixels")
        .and_then(Value::as_str)
        .and_then(first_two_ints)
        .map_or(1.0, |(pw, _)| (pw / w * 100.0).round() / 100.0);
    Some(Display {
        mode: format!("{w} x {h}"),
        refresh_hz,
        scale,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ps_lines_are_pid_to_whole_command_line() {
        let lines = ps_command_lines(
            "    1 /sbin/launchd\n 4321 /opt/tool/bin/bun services/always-on/main.ts --port 1\n  123 \n",
        );
        assert_eq!(lines.len(), 2);
        assert_eq!(lines[&1], "/sbin/launchd");
        assert_eq!(
            lines[&4321],
            "/opt/tool/bin/bun services/always-on/main.ts --port 1"
        );
    }

    #[test]
    fn power() {
        assert_eq!(
            power_source("Now drawing from 'AC Power'\n"),
            PowerSource::Ac
        );
        assert_eq!(
            power_source("Now drawing from 'Battery Power'\n -InternalBattery-0 80%"),
            PowerSource::Battery
        );
        assert_eq!(power_source(""), PowerSource::Unknown);
    }

    #[test]
    fn low_power() {
        assert_eq!(
            low_power_mode("Currently in use:\n sleep 0\n lowpowermode         0\n womp 1"),
            Some(false)
        );
        assert_eq!(low_power_mode(" lowpowermode 1"), Some(true));
        assert_eq!(low_power_mode(" lowpowermode 0\n powermode 1"), Some(true));
        assert_eq!(low_power_mode(" sleep 0"), None);
    }

    #[test]
    fn thermal_nominal_and_warning() {
        let ok = "Note: No thermal warning level has been recorded\nNote: No performance warning level has been recorded\nNote: No CPU power status has been recorded\n";
        assert_eq!(thermal_warning(ok), None);
        let limited = "Note: No thermal warning level has been recorded\nCPU_Scheduler_Limit \t= 100\nCPU_Available_CPUs \t= 12\nCPU_Speed_Limit \t= 70\n";
        assert_eq!(
            thermal_warning(limited).as_deref(),
            Some("CPU_Speed_Limit \t= 70")
        );
        assert_eq!(
            thermal_warning("CPU_Speed_Limit = 100\nCPU_Scheduler_Limit = 100"),
            None
        );
        assert!(thermal_warning("Thermal warning level: 1\n").is_some());
    }

    #[test]
    fn top_takes_the_last_block() {
        let out = "Processes: 969 total\nPID    COMMAND       %CPU\n1   old   99.0\n\nProcesses: 970 total\nLoad Avg: 1, 2, 3\n\nPID    COMMAND       %CPU\n10142  Google Chrome 54.2\n0      kernel_task   50.9\n77     top  0.4\n";
        let rows = top_last_block(out);
        assert_eq!(rows.len(), 3);
        assert_eq!(
            rows[0],
            TopRow {
                pid: 10142,
                command: "Google Chrome".into(),
                cpu: 54.2
            }
        );
        assert_eq!(rows[2].pid, 77);
    }

    #[test]
    fn sysctl_values() {
        assert_eq!(
            load_avg("{ 25.20 22.52 21.46 }"),
            Some([25.20, 22.52, 21.46])
        );
        assert_eq!(load_avg("garbage"), None);
        assert_eq!(
            boot_sec("{ sec = 1797240267, usec = 618488 } Mon Dec 14 10:24:27 2026"),
            Some(1_797_240_267)
        );
    }

    #[test]
    fn display_external_1x() {
        let j = r#"{"SPDisplaysDataType":[{"spdisplays_ndrvs":[{"_spdisplays_pixels":"1920 x 1080","_spdisplays_resolution":"1920 x 1080 @ 120.00Hz","spdisplays_main":"spdisplays_yes"}]}]}"#;
        assert_eq!(
            display(j),
            Some(Display {
                mode: "1920 x 1080".into(),
                refresh_hz: Some(120.0),
                scale: 1.0
            })
        );
    }

    #[test]
    fn display_retina_scale() {
        let j = r#"{"SPDisplaysDataType":[{"spdisplays_ndrvs":[{"_spdisplays_pixels":"3024 x 1964","_spdisplays_resolution":"1512 x 982 @ 120.00Hz","spdisplays_main":"spdisplays_yes"}]}]}"#;
        let d = display(j).unwrap();
        assert_eq!(
            (d.mode.as_str(), d.refresh_hz, d.scale),
            ("1512 x 982", Some(120.0), 2.0)
        );
        assert_eq!(display("{}"), None);
    }
}
