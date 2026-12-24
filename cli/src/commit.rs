use std::env;
use std::fs::{self, File};
use std::io;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use anyhow::{bail, Context, Result};

use crate::packages;
use crate::ui;

const REPO: &str = "vxperson/cyan1de";
const DEFAULT_ARCHIVE_BASE: &str = "https://github.com/vxperson/cyan1de/archive";

/// Validate a git commit-ish: short or full hexadecimal commit IDs only.
pub fn validate_commit(raw: &str) -> Result<String> {
    let commit = raw.trim();
    if commit.len() < 4 || commit.len() > 40 {
        bail!("invalid commit ID '{raw}': expected 4 to 40 hexadecimal characters");
    }
    if !commit.chars().all(|ch| ch.is_ascii_hexdigit()) {
        bail!("invalid commit ID '{raw}': expected hexadecimal characters only");
    }
    Ok(commit.to_ascii_lowercase())
}

fn archive_url(commit: &str) -> String {
    let base = env::var("CYANCTL_COMMIT_ARCHIVE_BASE")
        .unwrap_or_else(|_| DEFAULT_ARCHIVE_BASE.to_string());
    format!("{}/{commit}.tar.gz", base.trim_end_matches('/'))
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

fn download_archive(commit: &str, destination: &Path) -> Result<u64> {
    let url = archive_url(commit);
    let client = agent();
    let response = match client.get(&url).call() {
        Ok(response) => response,
        Err(ureq::Error::Status(404, _)) => {
            bail!("commit {commit} was not found in {REPO}; check the commit ID and try again")
        }
        Err(ureq::Error::Status(status, response)) => {
            let body = response.into_string().unwrap_or_default();
            let detail = body.trim();
            if detail.is_empty() {
                bail!("GitHub archive request failed with HTTP {status}");
            }
            bail!("GitHub archive request failed with HTTP {status}: {detail}");
        }
        Err(error) => {
            return Err(error).context("unable to download the commit archive from GitHub")
        }
    };
    let mut reader = response.into_reader();
    let mut file = File::create(destination)
        .with_context(|| format!("unable to create {}", destination.display()))?;
    let bytes = io::copy(&mut reader, &mut file)
        .with_context(|| format!("unable to write {}", destination.display()))?;
    Ok(bytes)
}

struct TempWorkspace {
    path: PathBuf,
}

impl Drop for TempWorkspace {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.path);
    }
}

pub struct CommitSource {
    pub commit: String,
    _workspace: TempWorkspace,
    config_root: PathBuf,
}

impl CommitSource {
    pub fn config_root(&self) -> &Path {
        &self.config_root
    }
}

fn unique_workspace() -> Result<TempWorkspace> {
    let stamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    let path = env::temp_dir().join(format!("cyanctl-commit-{}-{stamp}", std::process::id()));
    fs::create_dir_all(&path)
        .with_context(|| format!("unable to create temporary directory {}", path.display()))?;
    Ok(TempWorkspace { path })
}

fn extract_archive(archive: &Path, extract_dir: &Path) -> Result<()> {
    if !packages::command_available("tar") {
        bail!("tar is required to extract the commit archive");
    }
    let status = Command::new("tar")
        .arg("--no-same-owner")
        .arg("-xzf")
        .arg(archive)
        .arg("-C")
        .arg(extract_dir)
        .status()
        .context("failed to run tar to extract the commit archive")?;
    if !status.success() {
        bail!("tar failed to extract the commit archive (status {status})");
    }
    Ok(())
}

fn find_config_root(extract_dir: &Path) -> Result<PathBuf> {
    let mut roots = Vec::new();
    for entry in fs::read_dir(extract_dir)
        .with_context(|| format!("unable to read {}", extract_dir.display()))?
    {
        let entry = entry?;
        let path = entry.path();
        if path.is_dir() && path.join("config").is_dir() {
            roots.push(path.join("config"));
        }
    }
    match roots.len() {
        1 => Ok(roots.remove(0)),
        0 => bail!("commit archive does not contain a config/ directory"),
        _ => bail!("commit archive contains multiple config/ directories"),
    }
}

/// Download and extract the cyan1de configuration from a GitHub commit.
pub fn fetch_commit(raw_commit: &str) -> Result<CommitSource> {
    let commit = validate_commit(raw_commit)?;
    let workspace = unique_workspace()?;
    let extract_dir = workspace.path.join("extract");
    fs::create_dir_all(&extract_dir)
        .with_context(|| format!("unable to create {}", extract_dir.display()))?;
    let archive = workspace.path.join("cyan1de.tar.gz");

    ui::note(&format!(
        "Downloading configuration from commit {commit}..."
    ));
    let bytes = download_archive(&commit, &archive)?;
    ui::ok(&format!("Downloaded {bytes} bytes"));
    ui::note("Extracting commit archive...");
    extract_archive(&archive, &extract_dir)?;
    let config_root = find_config_root(&extract_dir)?;

    Ok(CommitSource {
        commit,
        _workspace: workspace,
        config_root,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_dir(label: &str) -> PathBuf {
        let stamp = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = env::temp_dir().join(format!(
            "cyanctl-commit-test-{label}-{}-{stamp}",
            std::process::id()
        ));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn validates_commit_ids() {
        assert_eq!(validate_commit("ABC1234").unwrap(), "abc1234");
        assert_eq!(
            validate_commit("0123456789abcdef0123456789abcdef01234567").unwrap(),
            "0123456789abcdef0123456789abcdef01234567"
        );
        assert!(validate_commit("").is_err());
        assert!(validate_commit("abc").is_err());
        assert!(validate_commit("main").is_err());
        assert!(validate_commit("../abc1234").is_err());
        assert!(validate_commit("abc1234 ").is_ok());
    }

    #[test]
    fn finds_extracted_config_directory() {
        let dir = temp_dir("find-config");
        let repo = dir.join("cyan1de-deadbeef");
        fs::create_dir_all(repo.join("config/quickshell")).unwrap();
        fs::write(repo.join("config/quickshell/settings.json"), b"{}").unwrap();
        let root = find_config_root(&dir).unwrap();
        assert_eq!(root, repo.join("config"));
        fs::remove_dir_all(&dir).unwrap();
    }
}
