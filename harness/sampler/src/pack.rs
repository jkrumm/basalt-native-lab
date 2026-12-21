//! `sampler pack`: gzip a campaign's `.jsonl` files and its env files, the form that is committed (PROTOCOL.md section 7).
//! Idempotent; a plain file next to an existing `.gz` is merged into it. summary.json stays plain.

use crate::error::{Error, Result};
use crate::results;
use flate2::{Compression, write::GzEncoder};
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

fn collect(dir: &Path, in_env: bool, out: &mut Vec<PathBuf>) -> Result<()> {
    for e in fs::read_dir(dir)? {
        let e = e?;
        let path = e.path();
        let name = e.file_name().to_string_lossy().into_owned();
        if e.file_type()?.is_dir() {
            collect(&path, name == "env", out)?;
        } else if name.ends_with(".jsonl") || (in_env && name.ends_with(".json")) {
            out.push(path);
        }
    }
    Ok(())
}

/// Gzip every plain results file of the campaign; returns the number of files packed.
pub fn run(results_dir: &Path, campaign: &str) -> Result<usize> {
    let root = results_dir.join(campaign);
    if !root.is_dir() {
        return Err(Error::usage(format!(
            "{} is not a directory",
            root.display()
        )));
    }
    let mut files = Vec::new();
    collect(&root, false, &mut files)?;
    files.sort();
    for plain in &files {
        let text = results::read_joined(plain)?.unwrap_or_default();
        let mut gz_name = plain.as_os_str().to_os_string();
        gz_name.push(".gz");
        let mut enc = GzEncoder::new(
            fs::File::create(PathBuf::from(&gz_name))?,
            Compression::best(),
        );
        enc.write_all(text.as_bytes())?;
        enc.finish()?;
        fs::remove_file(plain)?;
    }
    Ok(files.len())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn packs_and_reads_back_and_merges_later_lines() {
        let d = tempfile::tempdir().unwrap();
        let cell = d.path().join("c/agent/a/loc.jsonl");
        let env = d.path().join("c/env/e.json");
        for p in [&cell, &env] {
            fs::create_dir_all(p.parent().unwrap()).unwrap();
        }
        fs::write(&cell, "{\"v\":1}\n").unwrap();
        fs::write(&env, "{}").unwrap();
        fs::write(d.path().join("c/summary.json"), "{}").unwrap();
        assert_eq!(run(d.path(), "c").unwrap(), 2);
        assert!(!cell.exists() && !env.exists() && d.path().join("c/summary.json").exists());
        assert_eq!(
            results::read_joined(&cell).unwrap().as_deref(),
            Some("{\"v\":1}\n")
        );
        fs::write(&cell, "{\"v\":2}\n").unwrap();
        assert_eq!(run(d.path(), "c").unwrap(), 1);
        assert_eq!(
            results::read_joined(&cell).unwrap().as_deref(),
            Some("{\"v\":1}\n{\"v\":2}\n")
        );
        assert_eq!(run(d.path(), "c").unwrap(), 0);
    }
}
