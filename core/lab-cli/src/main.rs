//! `lab`: seed the database, fetch and verify the dataset, print the stats.

use clap::{Args, Parser, Subcommand};
use lab_core::dataset::{self, HttpSource, Manifest};
use lab_core::{Db, Seeded, seed, stats};
use std::path::{Path, PathBuf};
use std::process::ExitCode;

fn dataset_root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("../../dataset")
}

#[derive(Parser)]
#[command(name = "lab", about = "The Basalt Lab core: seed, dataset and stats")]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// Fill the database with the photos of the manifest and the seeded board.
    Seed {
        /// The SQLite file.
        #[arg(long, env = "LAB_DB")]
        db: PathBuf,
        /// The dataset manifest.
        #[arg(long, env = "LAB_MANIFEST", default_value_os_t = dataset_root().join("manifest.json"))]
        manifest: PathBuf,
    },
    /// Print counts of the database and the reader corpus.
    Stats {
        /// The SQLite file.
        #[arg(long, env = "LAB_DB")]
        db: PathBuf,
        /// The reader corpus directory (chapters/ and series.csv).
        #[arg(long, env = "LAB_READER", default_value_os_t = dataset_root().join("reader"))]
        reader: PathBuf,
    },
    /// Download or check the photo files.
    #[command(subcommand)]
    Dataset(DatasetCommand),
}

#[derive(Args)]
struct DatasetArgs {
    /// The directory of the image files (default: LAB_DATASET_DIR, else the lab home's dataset/images).
    #[arg(long)]
    dir: Option<PathBuf>,
    /// The dataset manifest.
    #[arg(long, env = "LAB_MANIFEST", default_value_os_t = dataset_root().join("manifest.json"))]
    manifest: PathBuf,
}

#[derive(Subcommand)]
enum DatasetCommand {
    /// Download the files that are missing, each checked by size and sha256. Exits 1 if any failed.
    Fetch(DatasetArgs),
    /// Check every file. Exits 1 and lists the files that are missing or have a wrong sha256.
    Verify(DatasetArgs),
}

fn run(cli: Cli) -> lab_core::Result<ExitCode> {
    match cli.command {
        Command::Seed { db, manifest } => {
            let mut db = Db::open(&db)?;
            match seed(&mut db, &manifest)? {
                Seeded::Fresh => println!("seeded"),
                Seeded::Unchanged => println!("already seeded"),
            }
        }
        Command::Stats { db, reader } => {
            if !db.exists() {
                return Err(lab_core::Error::NotFound(format!(
                    "database {}",
                    db.display()
                )));
            }
            let s = stats(&Db::open(&db)?, &reader)?;
            println!("photos {}", s.photos);
            println!("columns {}", s.columns);
            println!("cards {}", s.cards);
            println!("reader_words {}", s.reader_words);
            println!("series_points {}", s.series_points);
            println!("board_digest {}", s.board_digest);
        }
        Command::Dataset(DatasetCommand::Verify(args)) => {
            let manifest = Manifest::parse(&std::fs::read(&args.manifest)?)?;
            let dir = args.dir.unwrap_or_else(dataset::default_dir);
            let problems = dataset::verify(&manifest, &dir)?;
            for p in &problems {
                println!("{}: {}", p.id, p.reason);
            }
            println!(
                "verify: {} images, {} problems",
                manifest.images.len(),
                problems.len()
            );
            if !problems.is_empty() {
                return Ok(ExitCode::FAILURE);
            }
        }
        Command::Dataset(DatasetCommand::Fetch(args)) => {
            let bytes = std::fs::read(&args.manifest)?;
            let manifest = Manifest::parse(&bytes)?;
            let dir = args.dir.unwrap_or_else(dataset::default_dir);
            // The manifest goes beside the images: an app launched with no environment seeds its catalogue from it.
            if let Some(parent) = dir.parent() {
                std::fs::create_dir_all(parent)?;
                std::fs::write(parent.join("manifest.json"), &bytes)?;
            }
            let report = dataset::fetch(&manifest, &dir, &HttpSource)?;
            for p in report.failed.iter().take(20) {
                println!("{}: {}", p.id, p.reason);
            }
            println!(
                "fetch: {} present, {} downloaded, {} failed",
                report.present,
                report.downloaded,
                report.failed.len()
            );
            if !report.failed.is_empty() {
                return Ok(ExitCode::FAILURE);
            }
        }
    }
    Ok(ExitCode::SUCCESS)
}

fn main() -> ExitCode {
    match run(Cli::parse()) {
        Ok(code) => code,
        Err(e) => {
            eprintln!("lab: {e}");
            ExitCode::from(2)
        }
    }
}
