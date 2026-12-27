//! The port (PROTOCOL.md section 4): the launch arguments, the arm's data, the iPhone result files and the owner-lane
//! runner. Pure Rust: the calls into the system are `platform.rs`'s. The rules are the Rune arm's (arms/rune/app/src/port.rs).

use std::{
    fs,
    io::{self, Write as _},
    path::{Path, PathBuf},
};

/// A screen of the app.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Screen {
    #[default]
    Photos,
    Board,
    Reader,
    Theme,
    Due,
}

impl Screen {
    pub const ALL: [Screen; 5] = [
        Screen::Photos,
        Screen::Board,
        Screen::Reader,
        Screen::Theme,
        Screen::Due,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Screen::Photos => "photos",
            Screen::Board => "board",
            Screen::Reader => "reader",
            Screen::Theme => "theme",
            Screen::Due => "due",
        }
    }
}

/// A positive control (PROTOCOL.md section 3).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Control {
    Stall,
    Ballast,
    InputDelay,
}

/// What the harness asked for at launch.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Args {
    pub reset: bool,
    pub goto: Option<Screen>,
    pub control: Option<Control>,
}

impl Args {
    /// Reads the arguments after the program name: `--flag value` and `--flag=value`. Anything else (the system's
    /// `-psn_..`, nsh's own flags) is ignored.
    pub fn parse<I, S>(args: I) -> Result<Self, String>
    where
        I: IntoIterator<Item = S>,
        S: AsRef<str>,
    {
        let mut out = Self::default();
        let mut args = args.into_iter();
        while let Some(arg) = args.next() {
            let (flag, inline) = match arg.as_ref().split_once('=') {
                Some((flag, value)) => (flag.to_owned(), Some(value.to_owned())),
                None => (arg.as_ref().to_owned(), None),
            };
            let mut value = || {
                inline
                    .clone()
                    .or_else(|| args.next().map(|v| v.as_ref().to_owned()))
                    .ok_or_else(|| format!("{flag} needs a value"))
            };
            match flag.as_str() {
                "--lab-reset" => out.reset = true,
                "--lab-goto" => {
                    let name = value()?;
                    let screen = Screen::ALL.into_iter().find(|s| s.name() == name);
                    let screen =
                        screen.ok_or_else(|| format!("--lab-goto: unknown screen {name:?}"))?;
                    if out.goto.replace(screen).is_some() {
                        return Err("--lab-goto given twice".to_owned());
                    }
                }
                "--lab-control" => {
                    let control = match value()?.as_str() {
                        "stall" => Control::Stall,
                        "ballast" => Control::Ballast,
                        "input-delay" => Control::InputDelay,
                        other => return Err(format!("--lab-control: unknown control {other:?}")),
                    };
                    if out.control.replace(control).is_some() {
                        return Err("--lab-control given twice".to_owned());
                    }
                }
                _ => {}
            }
        }
        Ok(out)
    }
}

/// Where the arm's data and the dataset live.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Paths {
    /// The arm's own database and thumbnails.
    pub data: PathBuf,
    /// The photo files.
    pub images: PathBuf,
    /// The folder they are in, with `manifest.json` and `reader/`.
    pub dataset: PathBuf,
}

/// The lab's home: `BASALT_LAB_HOME`, else `~/BasaltLab` (the app's Application Support on the iPhone, whose home is
/// not writable).
pub fn lab_home() -> PathBuf {
    if let Some(home) = std::env::var_os("BASALT_LAB_HOME") {
        return PathBuf::from(home);
    }
    let home = PathBuf::from(std::env::var_os("HOME").unwrap_or_default());
    if cfg!(target_os = "ios") {
        home.join("Library/Application Support/BasaltLab")
    } else {
        home.join("BasaltLab")
    }
}

/// The arm's paths. `group` is the App Group container the iPhone shares the photos through
/// (`<container>/Library/dataset`, what `make dataset-phone` fills).
pub fn paths(home: &Path, arm: &str, images_env: Option<PathBuf>, group: Option<&Path>) -> Paths {
    let data = home.join("arms").join(arm);
    let dataset = group
        .map(|g| g.join("Library/dataset"))
        .unwrap_or_else(|| home.join("dataset"));
    let images = images_env.unwrap_or_else(|| dataset.join("images"));
    let dataset = images.parent().map_or(dataset, Path::to_path_buf);
    Paths {
        data,
        images,
        dataset,
    }
}

/// The photo and card counts.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct Counts {
    pub photos: u32,
    pub cards: u32,
}

/// `--lab-reset`: removes what a first launch would not have (spec/comparability.md): the arm's database and thumbnails,
/// and `cache`, nsh's own cache of images. nsh's Storage is cleared from TSX, which has it open.
pub fn wipe(data: &Path, cache: Option<&Path>) -> io::Result<()> {
    for dir in std::iter::once(data).chain(cache) {
        match fs::remove_dir_all(dir) {
            Err(e) if e.kind() != io::ErrorKind::NotFound => return Err(e),
            _ => {}
        }
    }
    Ok(())
}

/// The iPhone's `Documents/lab/results.jsonl`: started over at every launch with the `exec` line, one
/// `{"signpost":<name>,"t":<ms of mach_continuous_time>}` line each (harness/ios-runner/AGENTS.md).
#[derive(Debug, Clone)]
pub struct Stamps {
    file: PathBuf,
}

impl Stamps {
    pub fn start(file: PathBuf, exec_ms: Option<f64>) -> io::Result<Self> {
        if let Some(parent) = file.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::write(&file, "")?;
        let stamps = Self { file };
        if let Some(t) = exec_ms {
            stamps.append("exec", t)?;
        }
        Ok(stamps)
    }

    pub fn append(&self, signpost: &str, t: f64) -> io::Result<()> {
        append_line(
            &self.file,
            &format!("{{\"signpost\":\"{signpost}\",\"t\":{t:.1}}}"),
        )
    }
}

/// One `{"t","mib"}` line of `Documents/lab-footprint.jsonl`.
pub fn append_footprint(file: &Path, t: f64, mib: f64) -> io::Result<()> {
    append_line(file, &format!("{{\"t\":{t:.1},\"mib\":{mib:.1}}}"))
}

fn append_line(file: &Path, line: &str) -> io::Result<()> {
    let mut f = fs::OpenOptions::new()
        .append(true)
        .create(true)
        .open(file)?;
    f.write_all(format!("{line}\n").as_bytes())
}

/// The owner-lane runner of Lab > Run Measurement: `runner` and `runner_args` at the top of arm.toml.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Runner {
    pub program: String,
    pub args: Vec<String>,
}

impl Runner {
    pub fn parse(arm_file: &str) -> Option<Self> {
        let value = |key: &str| {
            arm_file
                .lines()
                .take_while(|l| !l.starts_with('['))
                .filter_map(|l| l.split_once('='))
                .find(|(k, _)| k.trim() == key)
                .map(|(_, v)| {
                    v.split('"')
                        .skip(1)
                        .step_by(2)
                        .map(str::to_owned)
                        .collect::<Vec<_>>()
                })
        };
        let program = value("runner")?.into_iter().next()?;
        Some(Self {
            program,
            args: value("runner_args").unwrap_or_default(),
        })
    }

    /// `LAB_RUNNER` replaces the program; a bare name is looked up in `<home>/bin`; `{campaign}` and `{root}`
    /// (`LAB_REPO`, else `<home>/repo`) are filled in.
    pub fn command(&self, home: &Path, campaign: &str) -> (PathBuf, Vec<String>) {
        let name = std::env::var("LAB_RUNNER")
            .ok()
            .filter(|v| !v.is_empty())
            .unwrap_or_else(|| self.program.clone());
        let program = if name.contains('/') {
            PathBuf::from(name)
        } else {
            home.join("bin").join(name)
        };
        let root =
            std::env::var("LAB_REPO").unwrap_or_else(|_| home.join("repo").display().to_string());
        let args = self
            .args
            .iter()
            .map(|a| a.replace("{campaign}", campaign).replace("{root}", &root))
            .collect();
        (program, args)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scratch(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("lab-nsh-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        dir
    }

    #[test]
    fn the_launch_arguments_are_read_in_both_spellings() {
        let args = Args::parse(["--lab-reset", "--lab-goto=board", "--lab-control", "stall"]);
        let want = Args {
            reset: true,
            goto: Some(Screen::Board),
            control: Some(Control::Stall),
        };
        assert_eq!(args, Ok(want));
        assert_eq!(Args::parse(["-psn_0_1", "--unknown"]), Ok(Args::default()));
    }

    #[test]
    fn a_wrong_launch_argument_is_an_error() {
        for args in [
            &["--lab-goto", "nowhere"][..],
            &["--lab-goto"],
            &["--lab-control=pause"],
            &["--lab-goto=board", "--lab-goto=theme"],
        ] {
            assert!(Args::parse(args).is_err(), "{args:?}");
        }
    }

    #[test]
    fn results_jsonl_holds_the_four_line_shapes() {
        let dir = scratch("stamps");
        let file = dir.join("lab/results.jsonl");
        Stamps::start(file.clone(), Some(1.0)).unwrap();
        let stamps = Stamps::start(file.clone(), Some(12.34)).unwrap();
        for (signpost, t) in [
            ("lab.ready", 20.0),
            ("lab.presented", 30.55),
            ("lab.stall", 41.0),
        ] {
            stamps.append(signpost, t).unwrap();
        }
        let want = [
            r#"{"signpost":"exec","t":12.3}"#,
            r#"{"signpost":"lab.ready","t":20.0}"#,
            r#"{"signpost":"lab.presented","t":30.6}"#,
            r#"{"signpost":"lab.stall","t":41.0}"#,
        ];
        let text = fs::read_to_string(&file).unwrap();
        assert_eq!(
            text.lines().collect::<Vec<_>>(),
            want,
            "one launch, four lines"
        );
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn a_footprint_line_is_time_and_mib() {
        let dir = scratch("footprint");
        fs::create_dir_all(&dir).unwrap();
        let file = dir.join("lab-footprint.jsonl");
        append_footprint(&file, 5.0, 61.26).unwrap();
        assert_eq!(
            fs::read_to_string(&file).unwrap(),
            "{\"t\":5.0,\"mib\":61.3}\n"
        );
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn the_iphone_reads_the_dataset_of_the_app_group() {
        let home = Path::new("/home");
        let phone = paths(home, "nsh", None, Some(Path::new("/group")));
        assert_eq!(phone.images, Path::new("/group/Library/dataset/images"));
        assert_eq!(phone.dataset, Path::new("/group/Library/dataset"));
        let mac = paths(home, "nsh", Some("/data/images".into()), None);
        assert_eq!(mac.data, Path::new("/home/arms/nsh"));
        assert_eq!(mac.dataset, Path::new("/data"));
    }

    #[test]
    fn a_reset_removes_the_data_and_the_cache() {
        let dir = scratch("reset");
        let (data, cache) = (dir.join("data"), dir.join("cache"));
        for sub in [data.join("thumbs"), cache.join("images")] {
            fs::create_dir_all(sub).unwrap();
        }
        fs::write(data.join("lab.db-wal"), "x").unwrap();
        wipe(&data, Some(&cache)).unwrap();
        assert!(!data.exists() && !cache.exists());
        wipe(&data, None).unwrap();
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn the_runner_comes_from_the_arm_file() {
        let arm = "id = \"x\"\nrunner = \"labdrive\"\nrunner_args = [\"--campaign\", \"{campaign}\"]\n[targets]\n";
        let runner = Runner::parse(arm).unwrap();
        assert_eq!(runner.program, "labdrive");
        assert_eq!(runner.args, ["--campaign", "{campaign}"]);
        assert_eq!(
            Runner::parse("id = \"x\"\n[targets]\nrunner = \"no\"\n"),
            None
        );
    }
}
