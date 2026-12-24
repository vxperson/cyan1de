use std::cmp::Ordering;
use std::env;
use std::fs::{self, File};
use std::io;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;

use anyhow::{anyhow, bail, Context, Result};
use chrono::Local;
use serde::Deserialize;
use sha2::{Digest, Sha256};

use crate::packages;
use crate::ui;

const REPO: &str = "vxperson/cyan1de";
const DEFAULT_RELEASE_API: &str = "https://api.github.com/repos/vxperson/cyan1de/releases/latest";

#[derive(Deserialize)]
struct Release {
    tag_name: String,
    #[serde(default)]
    html_url: Option<String>,
    #[serde(default)]
    assets: Vec<ReleaseAsset>,
}

#[derive(Deserialize)]
struct ReleaseAsset {
    name: String,
    browser_download_url: String,
    #[serde(default)]
    size: Option<u64>,
}

pub struct UpdateOptions {
    pub check: bool,
    pub force: bool,
    pub no_config: bool,
}

struct TempPackage {
    path: PathBuf,
}

impl Drop for TempPackage {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.path);
    }
}

fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new()
        .timeout_connect(Duration::from_secs(15))
        .timeout_read(Duration::from_secs(120))
        .user_agent(&format!(
            "cyanctl/{} (+https://github.com/{REPO})",
            env!("CARGO_PKG_VERSION")
        ))
        .build()
}

fn fetch_latest_release(agent: &ureq::Agent) -> Result<Release> {
    let url = env::var("CYANCTL_RELEASE_API").unwrap_or_else(|_| DEFAULT_RELEASE_API.to_string());
    match agent
        .get(&url)
        .set("Accept", "application/vnd.github+json")
        .call()
    {
        Ok(response) => response
            .into_json::<Release>()
            .context("GitHub returned an invalid release response"),
        Err(ureq::Error::Status(404, _)) => bail!(
            "no GitHub release was found for {REPO}; publish a release with a .pkg.tar.zst asset first"
        ),
        Err(ureq::Error::Status(status, response)) => {
            let body = response.into_string().unwrap_or_default();
            let detail = body.trim();
            if detail.is_empty() {
                bail!("GitHub release request failed with HTTP {status}");
            }
            bail!("GitHub release request failed with HTTP {status}: {detail}");
        }
        Err(error) => Err(error).context("unable to contact GitHub for the latest release"),
    }
}

fn select_package_asset(release: &Release) -> Result<&ReleaseAsset> {
    let mut candidates: Vec<&ReleaseAsset> = release
        .assets
        .iter()
        .filter(|asset| asset.name.ends_with(".pkg.tar.zst"))
        .collect();
    if candidates.is_empty() {
        bail!(
            "release {} does not contain a .pkg.tar.zst package asset",
            release.tag_name
        );
    }
    candidates.sort_by_key(|asset| {
        let name = asset.name.as_str();
        let preferred = if name.starts_with("cyanctl-") && name.contains("x86_64") {
            0
        } else if name.contains("x86_64") {
            1
        } else {
            2
        };
        (preferred, name.to_string())
    });
    Ok(candidates[0])
}

fn select_checksum_asset<'a>(
    release: &'a Release,
    package: &ReleaseAsset,
) -> Option<&'a ReleaseAsset> {
    let candidates = [
        format!("{}.sha256", package.name),
        format!("{}.sha256", package.name.trim_end_matches(".pkg.tar.zst")),
        "SHA256SUMS".to_string(),
        "sha256sums.txt".to_string(),
    ];
    release
        .assets
        .iter()
        .find(|asset| candidates.iter().any(|name| name == &asset.name))
}

fn download_to_file(agent: &ureq::Agent, url: &str, path: &Path) -> Result<u64> {
    let response = agent
        .get(url)
        .call()
        .with_context(|| format!("unable to download {url}"))?;
    let mut reader = response.into_reader();
    let mut file =
        File::create(path).with_context(|| format!("unable to create {}", path.display()))?;
    let bytes = io::copy(&mut reader, &mut file)
        .with_context(|| format!("unable to write {}", path.display()))?;
    Ok(bytes)
}

fn download_text(agent: &ureq::Agent, url: &str) -> Result<String> {
    agent
        .get(url)
        .call()
        .with_context(|| format!("unable to download checksum file {url}"))?
        .into_string()
        .context("checksum file was not valid UTF-8")
}

fn verify_checksum(
    agent: &ureq::Agent,
    release: &Release,
    package: &ReleaseAsset,
    downloaded: &Path,
) -> Result<()> {
    let Some(checksum_asset) = select_checksum_asset(release, package) else {
        ui::note("Release has no checksum asset; skipping checksum verification.");
        return Ok(());
    };
    let text = download_text(agent, &checksum_asset.browser_download_url)?;
    let expected = text
        .lines()
        .find_map(|line| {
            let mut parts = line.split_whitespace();
            let hash = parts.next()?;
            let name = parts.next().unwrap_or(package.name.as_str());
            let normalized = name.trim_start_matches('*');
            if normalized == package.name {
                Some(hash.to_ascii_lowercase())
            } else {
                None
            }
        })
        .or_else(|| {
            text.split_whitespace()
                .next()
                .filter(|word| word.len() == 64)
                .map(|word| word.to_ascii_lowercase())
        })
        .ok_or_else(|| {
            anyhow!(
                "could not find a SHA-256 entry for {} in {}",
                package.name,
                checksum_asset.name
            )
        })?;

    let mut file = File::open(downloaded)?;
    let mut hasher = Sha256::new();
    io::copy(&mut file, &mut hasher)?;
    let actual = hex::encode(hasher.finalize());
    if actual != expected {
        bail!(
            "checksum mismatch for {}: expected {}, got {}",
            package.name,
            expected,
            actual
        );
    }
    ui::ok(&format!("Verified SHA-256 for {}", package.name));
    Ok(())
}

fn latest_version(tag: &str) -> String {
    tag.trim().trim_start_matches(['v', 'V']).to_string()
}

fn version_parts(version: &str) -> Vec<u64> {
    version
        .split('.')
        .map(|part| {
            let digits: String = part.chars().take_while(|ch| ch.is_ascii_digit()).collect();
            digits.parse::<u64>().unwrap_or(0)
        })
        .collect()
}

fn compare_versions(candidate: &str, current: &str) -> Ordering {
    let left = latest_version(candidate);
    let right = latest_version(current);
    let mut a = version_parts(&left);
    let mut b = version_parts(&right);
    let len = a.len().max(b.len());
    a.resize(len, 0);
    b.resize(len, 0);
    match a.cmp(&b) {
        Ordering::Equal => left.cmp(&right),
        other => other,
    }
}

fn package_path() -> Result<PathBuf> {
    let stamp = Local::now().format("%Y%m%d%H%M%S");
    Ok(env::temp_dir().join(format!(
        "cyanctl-update-{}-{stamp}.pkg.tar.zst",
        std::process::id()
    )))
}

fn refresh_configuration() -> Result<()> {
    let binary = if Path::new("/usr/bin/cyanctl").is_file() {
        PathBuf::from("/usr/bin/cyanctl")
    } else {
        env::current_exe().context("unable to locate the cyanctl executable")?
    };
    let status = Command::new(&binary)
        .arg("repair")
        .status()
        .with_context(|| format!("unable to run {} repair", binary.display()))?;
    if !status.success() {
        bail!("updated cyanctl failed to refresh the configuration");
    }
    Ok(())
}

pub fn update(options: &UpdateOptions) -> Result<()> {
    let client = agent();
    ui::heading("Update cyanctl");
    ui::note("Checking the latest GitHub release...");
    let release = fetch_latest_release(&client)?;
    let asset = select_package_asset(&release)?;
    let latest = latest_version(&release.tag_name);
    let current = env!("CARGO_PKG_VERSION");

    ui::ok(&format!(
        "Latest release: {} ({})",
        release.tag_name, asset.name
    ));
    if let Some(size) = asset.size {
        ui::note(&format!("Package size: {} bytes", size));
    }

    if options.check {
        match compare_versions(&latest, current) {
            Ordering::Greater => ui::note(&format!(
                "cyanctl {current} installed; {} is available",
                release.tag_name
            )),
            Ordering::Equal => ui::ok(&format!("cyanctl {current} is up to date")),
            Ordering::Less => ui::ok(&format!(
                "cyanctl {current} is newer than the latest release {}",
                release.tag_name
            )),
        }
        return Ok(());
    }

    if !options.force {
        match compare_versions(&latest, current) {
            Ordering::Equal => {
                ui::ok(&format!("cyanctl {current} is already the latest release"));
                if !options.no_config {
                    ui::note("Refreshing the installed dotfiles...");
                    refresh_configuration()?;
                }
                return Ok(());
            }
            Ordering::Less => {
                ui::ok(&format!(
                    "cyanctl {current} is newer than the latest release {}; use --force to reinstall it",
                    release.tag_name
                ));
                return Ok(());
            }
            Ordering::Greater => {}
        }
    }

    let temp = TempPackage {
        path: package_path()?,
    };
    ui::note(&format!("Downloading {}...", asset.name));
    let downloaded = download_to_file(&client, &asset.browser_download_url, &temp.path)?;
    ui::ok(&format!("Downloaded {downloaded} bytes"));
    verify_checksum(&client, &release, asset, &temp.path)?;

    if !packages::command_available("pacman") {
        bail!("pacman is required to install the downloaded Arch package");
    }
    ui::note("Installing the package with pacman...");
    let args = vec![
        "-U".to_string(),
        "--noconfirm".to_string(),
        temp.path.to_string_lossy().into_owned(),
    ];
    let status = packages::privileged_command("pacman", &args)?
        .status()
        .context("failed to run pacman")?;
    if !status.success() {
        bail!("pacman failed to install the update (status {status})");
    }

    if !options.no_config {
        ui::note("Refreshing the installed dotfiles (user settings are preserved)...");
        refresh_configuration()?;
    }
    ui::heading("Done");
    ui::ok(&format!("cyanctl updated to {}", release.tag_name));
    if let Some(url) = release.html_url {
        ui::note(&format!("Release notes: {url}"));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn compares_release_versions() {
        assert_eq!(compare_versions("v0.1.0", "0.1.0"), Ordering::Equal);
        assert_eq!(compare_versions("v0.2.0", "0.1.9"), Ordering::Greater);
        assert_eq!(compare_versions("v0.1.10", "0.1.9"), Ordering::Greater);
        assert_eq!(compare_versions("v0.1.0", "0.1.1"), Ordering::Less);
    }

    #[test]
    fn selects_cyanctl_arch_package_asset() {
        let release = Release {
            tag_name: "v0.2.0".to_string(),
            html_url: None,
            assets: vec![
                ReleaseAsset {
                    name: "source.tar.gz".to_string(),
                    browser_download_url: "https://example.invalid/source.tar.gz".to_string(),
                    size: None,
                },
                ReleaseAsset {
                    name: "cyanctl-0.2.0-1-x86_64.pkg.tar.zst".to_string(),
                    browser_download_url: "https://example.invalid/cyanctl.pkg.tar.zst".to_string(),
                    size: Some(42),
                },
            ],
        };
        let asset = select_package_asset(&release).unwrap();
        assert_eq!(asset.name, "cyanctl-0.2.0-1-x86_64.pkg.tar.zst");
    }
}
