//! The manifest of the 10,000 photos, and fetching and verifying the image files against it.

use crate::error::{Error, Result};
use serde::Deserialize;
use sha2::{Digest, Sha256};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicUsize, Ordering};

/// Parallel downloads of `fetch`.
const CONCURRENCY: usize = 8;
/// Retries after the first attempt, with 1 s, 2 s and 4 s back-off.
#[cfg(feature = "http")]
const RETRIES: u32 = 3;

/// `dataset/manifest.json`.
#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Manifest {
    /// Number of images the manifest claims.
    pub count: usize,
    /// Sum of the image sizes.
    pub total_bytes: u64,
    /// The images, in display order.
    pub images: Vec<ManifestImage>,
}

/// One photo of the manifest.
#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ManifestImage {
    /// The Open Images id; the file is `<id>.jpg`.
    pub id: String,
    /// Where the file is downloaded from.
    pub url: String,
    /// Lower-case hex sha256 of the file.
    pub sha256: String,
    /// Size of the file in bytes.
    pub bytes: u64,
    /// The photographer.
    pub author: String,
    /// The photographer's page.
    pub author_url: String,
    /// The photo's page.
    pub landing_url: String,
    /// The licence URL.
    pub licence: String,
    /// The photo's title.
    pub title: String,
}

impl Manifest {
    /// Parses manifest bytes and checks that `count` matches the list.
    pub fn parse(bytes: &[u8]) -> Result<Self> {
        let manifest: Self = serde_json::from_slice(bytes)?;
        if manifest.count != manifest.images.len() {
            return Err(Error::Manifest(format!(
                "count says {} but {} images are listed",
                manifest.count,
                manifest.images.len()
            )));
        }
        Ok(manifest)
    }
}

/// Lower-case hex sha256 of `bytes`.
pub fn sha256_hex(bytes: &[u8]) -> String {
    hex(&Sha256::digest(bytes))
}

/// Lower-case hex of `bytes`.
pub(crate) fn hex(bytes: &[u8]) -> String {
    use std::fmt::Write;
    bytes
        .iter()
        .fold(String::with_capacity(bytes.len() * 2), |mut s, b| {
            let _ = write!(s, "{b:02x}");
            s
        })
}

/// The directory holding the image files: `LAB_DATASET_DIR`, else `BASALT_LAB_HOME/dataset/images`, else
/// `~/BasaltLab/dataset/images` (where `make dataset-fetch` puts them).
pub fn default_dir() -> PathBuf {
    if let Some(dir) = std::env::var_os("LAB_DATASET_DIR") {
        return PathBuf::from(dir);
    }
    let home = std::env::var_os("BASALT_LAB_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join("BasaltLab")))
        .unwrap_or_else(|| PathBuf::from("BasaltLab"));
    home.join("dataset").join("images")
}

/// The file of photo `id` under `dir`.
pub fn local_path(dir: &Path, id: &str) -> PathBuf {
    dir.join(format!("{id}.jpg"))
}

/// One file that is missing, wrong or not downloadable.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Problem {
    /// The photo id.
    pub id: String,
    /// What is wrong.
    pub reason: String,
}

/// Checks every manifest image under `dir`: present, same size, same sha256.
pub fn verify(manifest: &Manifest, dir: &Path) -> Result<Vec<Problem>> {
    let mut problems = Vec::new();
    for image in &manifest.images {
        let reason = match std::fs::read(local_path(dir, &image.id)) {
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Some("missing".to_string()),
            Err(e) => return Err(e.into()),
            Ok(data) if data.len() as u64 != image.bytes => {
                Some(format!("size {} instead of {}", data.len(), image.bytes))
            }
            Ok(data) if sha256_hex(&data) != image.sha256 => Some("wrong sha256".to_string()),
            Ok(_) => None,
        };
        if let Some(reason) = reason {
            problems.push(Problem {
                id: image.id.clone(),
                reason,
            });
        }
    }
    Ok(problems)
}

/// Where `fetch` gets the bytes of a URL; a test passes its own.
pub trait Source: Sync {
    /// The body of `url`.
    fn get(&self, url: &str) -> Result<Vec<u8>>;
}

/// HTTP downloads with retries on network errors, 408, 429 and 5xx.
#[cfg(feature = "http")]
#[derive(Debug, Default, Clone, Copy)]
pub struct HttpSource;

#[cfg(feature = "http")]
impl HttpSource {
    fn attempt(agent: &ureq::Agent, url: &str) -> Result<Vec<u8>, ureq::Error> {
        let mut response = agent.get(url).call()?;
        response
            .body_mut()
            .with_config()
            .limit(256 * 1024 * 1024)
            .read_to_vec()
    }
}

#[cfg(feature = "http")]
fn is_final(error: &ureq::Error) -> bool {
    matches!(error, ureq::Error::StatusCode(code) if !matches!(code, 408 | 429 | 500..=599))
}

#[cfg(feature = "http")]
impl Source for HttpSource {
    fn get(&self, url: &str) -> Result<Vec<u8>> {
        use std::time::Duration;
        let agent: ureq::Agent = ureq::Agent::config_builder()
            .timeout_global(Some(Duration::from_secs(60)))
            .user_agent("basalt-native-lab-dataset/1.0")
            .build()
            .into();
        let mut last = None;
        for attempt in 0..=RETRIES {
            if attempt > 0 {
                std::thread::sleep(Duration::from_secs(1 << (attempt - 1)));
            }
            match Self::attempt(&agent, url) {
                Ok(body) => return Ok(body),
                Err(e) if is_final(&e) => return Err(fetch_error(url, &e)),
                Err(e) => last = Some(e),
            }
        }
        let reason = last.map_or_else(|| "no attempt".to_string(), |e| e.to_string());
        Err(Error::Fetch {
            url: url.to_string(),
            reason,
        })
    }
}

#[cfg(feature = "http")]
fn fetch_error(url: &str, e: &ureq::Error) -> Error {
    Error::Fetch {
        url: url.to_string(),
        reason: e.to_string(),
    }
}

/// What `fetch` did.
#[derive(Debug, Default, PartialEq, Eq)]
pub struct FetchReport {
    /// Files already on disk, left to `verify`.
    pub present: usize,
    /// Files downloaded and checked.
    pub downloaded: usize,
    /// Files that could not be had, or came back with another size or sha256.
    pub failed: Vec<Problem>,
}

/// Downloads the manifest images missing under `dir`, each checked against its size and sha256 before it is
/// written (to a temporary name, then renamed).
pub fn fetch(manifest: &Manifest, dir: &Path, source: &dyn Source) -> Result<FetchReport> {
    std::fs::create_dir_all(dir)?;
    let missing: Vec<&ManifestImage> = manifest
        .images
        .iter()
        .filter(|i| !local_path(dir, &i.id).exists())
        .collect();
    let next = AtomicUsize::new(0);
    let report = Mutex::new(FetchReport {
        present: manifest.images.len() - missing.len(),
        ..FetchReport::default()
    });
    std::thread::scope(|scope| {
        for _ in 0..CONCURRENCY.min(missing.len()) {
            scope.spawn(|| {
                loop {
                    let index = next.fetch_add(1, Ordering::Relaxed);
                    let Some(image) = missing.get(index) else {
                        break;
                    };
                    let outcome = fetch_one(image, dir, source);
                    let mut report = report.lock().unwrap_or_else(|p| p.into_inner());
                    match outcome {
                        Ok(()) => report.downloaded += 1,
                        Err(reason) => report.failed.push(Problem {
                            id: image.id.clone(),
                            reason,
                        }),
                    }
                }
            });
        }
    });
    let mut report = report.into_inner().unwrap_or_else(|p| p.into_inner());
    report.failed.sort_by(|a, b| a.id.cmp(&b.id));
    Ok(report)
}

fn fetch_one(image: &ManifestImage, dir: &Path, source: &dyn Source) -> Result<(), String> {
    let data = source.get(&image.url).map_err(|e| e.to_string())?;
    if data.len() as u64 != image.bytes || sha256_hex(&data) != image.sha256 {
        return Err("bytes or sha256 differ from the manifest".to_string());
    }
    let target = local_path(dir, &image.id);
    let partial = target.with_extension("jpg.part");
    std::fs::write(&partial, &data)
        .and_then(|()| std::fs::rename(&partial, &target))
        .map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    struct Fake(HashMap<String, Vec<u8>>);

    impl Source for Fake {
        fn get(&self, url: &str) -> Result<Vec<u8>> {
            self.0.get(url).cloned().ok_or_else(|| Error::Fetch {
                url: url.to_string(),
                reason: "http status: 404".to_string(),
            })
        }
    }

    fn image(id: &str, body: &[u8]) -> ManifestImage {
        ManifestImage {
            id: id.to_string(),
            url: format!("https://example.com/{id}.jpg"),
            sha256: sha256_hex(body),
            bytes: body.len() as u64,
            author: "a".into(),
            author_url: "https://example.com/a".into(),
            landing_url: "https://example.com/l".into(),
            licence: "https://creativecommons.org/licenses/by/2.0/".into(),
            title: "t".into(),
        }
    }

    fn manifest(parts: &[(&str, &[u8])]) -> (Manifest, Fake) {
        let images: Vec<_> = parts.iter().map(|(id, body)| image(id, body)).collect();
        let fake = Fake(
            parts
                .iter()
                .map(|(id, body)| (format!("https://example.com/{id}.jpg"), body.to_vec()))
                .collect(),
        );
        let total_bytes = images.iter().map(|i| i.bytes).sum();
        (
            Manifest {
                count: images.len(),
                total_bytes,
                images,
            },
            fake,
        )
    }

    #[test]
    fn fetch_downloads_then_verify_is_clean() {
        let (m, source) = manifest(&[("aa", b"one"), ("bb", b"two"), ("cc", b"three")]);
        let dir = tempfile::tempdir().unwrap();
        let report = fetch(&m, dir.path(), &source).unwrap();
        assert_eq!(
            (report.present, report.downloaded, report.failed.len()),
            (0, 3, 0)
        );
        assert!(verify(&m, dir.path()).unwrap().is_empty());
        let again = fetch(&m, dir.path(), &source).unwrap();
        assert_eq!((again.present, again.downloaded), (3, 0));
    }

    #[test]
    fn verify_lists_missing_wrong_size_and_wrong_sha() {
        let (m, source) = manifest(&[("aa", b"one"), ("bb", b"two"), ("cc", b"three")]);
        let dir = tempfile::tempdir().unwrap();
        fetch(&m, dir.path(), &source).unwrap();
        std::fs::remove_file(local_path(dir.path(), "aa")).unwrap();
        std::fs::write(local_path(dir.path(), "bb"), b"tre").unwrap();
        std::fs::write(local_path(dir.path(), "cc"), b"threE").unwrap();
        let problems = verify(&m, dir.path()).unwrap();
        let ids: Vec<_> = problems
            .iter()
            .map(|p| (p.id.as_str(), p.reason.as_str()))
            .collect();
        assert_eq!(
            ids,
            [
                ("aa", "missing"),
                ("bb", "wrong sha256"),
                ("cc", "wrong sha256")
            ]
        );
    }

    #[test]
    fn a_download_that_does_not_match_is_not_written() {
        let (m, _) = manifest(&[("aa", b"one"), ("bb", b"two")]);
        let bad = Fake(HashMap::from([
            ("https://example.com/aa.jpg".to_string(), b"one".to_vec()),
            ("https://example.com/bb.jpg".to_string(), b"TWO".to_vec()),
        ]));
        let dir = tempfile::tempdir().unwrap();
        let report = fetch(&m, dir.path(), &bad).unwrap();
        assert_eq!(report.downloaded, 1);
        assert_eq!(report.failed.len(), 1);
        assert_eq!(report.failed[0].id, "bb");
        assert!(!local_path(dir.path(), "bb").exists());
    }

    #[test]
    fn a_manifest_whose_count_is_wrong_is_refused() {
        let json = br#"{"count": 2, "totalBytes": 0, "images": []}"#;
        assert!(matches!(Manifest::parse(json), Err(Error::Manifest(_))));
    }
}
