// lab-core behind the Contract app: a database in the module's own folder, seeded from the manifest beside the dataset's
// images. The manifest is read at run time: Exact refuses a provider crate that includes a file outside its crates.
use std::path::PathBuf;

use super::api::{Context, Info, InfoArgs, Operations};

#[derive(Default)]
pub struct Provider;

impl Operations for Provider {
    fn info(&mut self, context: &Context, _: InfoArgs) -> Result<Info, String> {
        info(context).inspect_err(|e| eprintln!("lab: {e}"))
    }
}

/// `manifest.json` in the dataset folder, one above lab-core's images folder. A simulator app's `HOME` is its own
/// container, so there the host's lab home is taken from `SIMULATOR_HOST_HOME`.
fn manifest_path() -> PathBuf {
    let overridden =
        std::env::var_os("LAB_DATASET_DIR").or_else(|| std::env::var_os("BASALT_LAB_HOME"));
    let images = match std::env::var_os("SIMULATOR_HOST_HOME") {
        Some(home) if overridden.is_none() => PathBuf::from(home).join("BasaltLab/dataset/images"),
        _ => lab_core::dataset::default_dir(),
    };
    images.with_file_name("manifest.json")
}

fn info(context: &Context) -> Result<Info, String> {
    let dir = context.data_dir()?;
    std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    let manifest = manifest_path();
    let mut db = lab_core::Db::open(&dir.join("lab.sqlite")).map_err(|e| e.to_string())?;
    lab_core::seed(&mut db, &manifest).map_err(|e| format!("{}: {e}", manifest.display()))?;
    let photos = lab_core::photos::count(&db).map_err(|e| e.to_string())?;

    Ok(Info {
        photos: photos as f64,
    })
}
