//! The launch arguments of the port (PROTOCOL.md section 4): `--lab-reset`, `--lab-goto <screen>`,
//! `--lab-control <stall|ballast|input-delay>`. Anything else on the command line is the system's (`-psn_..`) and is ignored.

use std::fmt;

use serde::Serialize;

/// A screen of the app.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Screen {
    /// The photo grid.
    Photos,
    /// The board.
    Board,
    /// The reader.
    Reader,
    /// The theme screen.
    Theme,
}

/// A positive control (PROTOCOL.md section 3).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "kebab-case")]
pub enum Control {
    /// 40 ms stall of the next frame, every 60 frames.
    Stall,
    /// 200 MiB held and touched.
    Ballast,
    /// The reaction to an input waits 50 ms.
    InputDelay,
}

/// What the harness asked for at launch.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Port {
    /// Wipe the app data and the thumbnail cache before opening them.
    pub reset: bool,
    /// Open this screen first.
    pub goto: Option<Screen>,
    /// Run this positive control.
    pub control: Option<Control>,
}

/// A port argument that cannot be honoured.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PortError {
    /// The flag needs a value and the command line ended.
    MissingValue(&'static str),
    /// `--lab-goto` named no screen.
    UnknownScreen(String),
    /// `--lab-control` named no control.
    UnknownControl(String),
    /// A value flag appeared twice.
    Repeated(&'static str),
}

impl fmt::Display for PortError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::MissingValue(flag) => write!(f, "{flag} needs a value"),
            Self::UnknownScreen(v) => write!(
                f,
                "--lab-goto: unknown screen {v:?} (photos, board, reader, theme)"
            ),
            Self::UnknownControl(v) => {
                write!(
                    f,
                    "--lab-control: unknown control {v:?} (stall, ballast, input-delay)"
                )
            }
            Self::Repeated(flag) => write!(f, "{flag} given twice"),
        }
    }
}

impl std::error::Error for PortError {}

impl Screen {
    fn parse(value: &str) -> Result<Self, PortError> {
        match value {
            "photos" => Ok(Self::Photos),
            "board" => Ok(Self::Board),
            "reader" => Ok(Self::Reader),
            "theme" => Ok(Self::Theme),
            other => Err(PortError::UnknownScreen(other.to_owned())),
        }
    }
}

impl Control {
    fn parse(value: &str) -> Result<Self, PortError> {
        match value {
            "stall" => Ok(Self::Stall),
            "ballast" => Ok(Self::Ballast),
            "input-delay" => Ok(Self::InputDelay),
            other => Err(PortError::UnknownControl(other.to_owned())),
        }
    }
}

impl Port {
    /// Reads the arguments after the program name. Both `--flag value` and `--flag=value` are accepted.
    pub fn parse<I, S>(args: I) -> Result<Self, PortError>
    where
        I: IntoIterator<Item = S>,
        S: AsRef<str>,
    {
        let mut port = Self::default();
        let mut args = args.into_iter();
        while let Some(arg) = args.next() {
            let (flag, inline) = match arg.as_ref().split_once('=') {
                Some((flag, value)) => (flag.to_owned(), Some(value.to_owned())),
                None => (arg.as_ref().to_owned(), None),
            };
            let mut value = |name: &'static str| {
                inline
                    .clone()
                    .or_else(|| args.next().map(|v| v.as_ref().to_owned()))
                    .ok_or(PortError::MissingValue(name))
            };
            match flag.as_str() {
                "--lab-reset" => port.reset = true,
                "--lab-goto" => {
                    let screen = Screen::parse(&value("--lab-goto")?)?;
                    if port.goto.replace(screen).is_some() {
                        return Err(PortError::Repeated("--lab-goto"));
                    }
                }
                "--lab-control" => {
                    let control = Control::parse(&value("--lab-control")?)?;
                    if port.control.replace(control).is_some() {
                        return Err(PortError::Repeated("--lab-control"));
                    }
                }
                _ => {}
            }
        }
        Ok(port)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn no_arguments_is_the_default_port() {
        assert_eq!(Port::parse(Vec::<String>::new()), Ok(Port::default()));
    }

    #[test]
    fn the_three_flags() {
        let port = Port::parse([
            "--lab-reset",
            "--lab-goto",
            "board",
            "--lab-control",
            "input-delay",
        ])
        .unwrap_or_default();
        assert_eq!(
            port,
            Port {
                reset: true,
                goto: Some(Screen::Board),
                control: Some(Control::InputDelay)
            }
        );
    }

    #[test]
    fn the_equals_form_works() {
        let port = Port::parse(["--lab-goto=reader", "--lab-control=stall"]).unwrap_or_default();
        assert_eq!(port.goto, Some(Screen::Reader));
        assert_eq!(port.control, Some(Control::Stall));
    }

    #[test]
    fn every_screen_and_control_parses() {
        for (name, screen) in [
            ("photos", Screen::Photos),
            ("board", Screen::Board),
            ("reader", Screen::Reader),
            ("theme", Screen::Theme),
        ] {
            assert_eq!(
                Port::parse(["--lab-goto", name]).map(|p| p.goto),
                Ok(Some(screen))
            );
        }
        for (name, control) in [
            ("stall", Control::Stall),
            ("ballast", Control::Ballast),
            ("input-delay", Control::InputDelay),
        ] {
            assert_eq!(
                Port::parse(["--lab-control", name]).map(|p| p.control),
                Ok(Some(control))
            );
        }
    }

    #[test]
    fn system_arguments_are_ignored() {
        assert_eq!(
            Port::parse(["-psn_0_12345", "--other", "x"]),
            Ok(Port::default())
        );
    }

    #[test]
    fn bad_input_is_named() {
        assert_eq!(
            Port::parse(["--lab-goto"]),
            Err(PortError::MissingValue("--lab-goto"))
        );
        assert_eq!(
            Port::parse(["--lab-goto", "map"]),
            Err(PortError::UnknownScreen("map".into()))
        );
        assert_eq!(
            Port::parse(["--lab-control", "fast"]),
            Err(PortError::UnknownControl("fast".into()))
        );
        assert_eq!(
            Port::parse(["--lab-goto", "board", "--lab-goto=reader"]),
            Err(PortError::Repeated("--lab-goto"))
        );
    }

    #[test]
    fn the_page_sees_lowercase_names() {
        assert_eq!(
            serde_json::to_string(&Screen::Photos).unwrap_or_default(),
            "\"photos\""
        );
        assert_eq!(
            serde_json::to_string(&Control::InputDelay).unwrap_or_default(),
            "\"input-delay\""
        );
    }
}
