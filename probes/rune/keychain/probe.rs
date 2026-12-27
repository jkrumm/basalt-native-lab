//! Keychain: `rune::credentials`, the platform store (the Keychain on macOS). Not a headless run, which would get an
//! in-memory store: `is_persistent` is checked.

use rune::credentials::{CredentialError, Credentials};

pub fn run() -> ! {
    let store = Credentials::system();
    let service = "dev.basaltlab.probe.rune";
    let outcome = round_trip(&store, service);
    let code = match outcome {
        Ok(line) => {
            crate::say(&line);
            0
        }
        Err(error) => {
            crate::say(&format!("Credentials failed: {error:?}"));
            1
        }
    };
    crate::finish(code)
}

fn round_trip(store: &Credentials, service: &str) -> Result<String, CredentialError> {
    store.write(service, "probe", b"round-trip")?;
    let got = store.read(service)?.map(|found| String::from_utf8_lossy(found.secret()).into_owned());
    let deleted = store.delete(service)?;
    Ok(format!("persistent {}, read {got:?}, deleted {deleted}", store.is_persistent()))
}
