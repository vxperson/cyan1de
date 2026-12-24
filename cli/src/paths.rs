use std::env;
use std::fs;
use std::path::PathBuf;

use anyhow::{anyhow, Result};

pub fn home() -> Result<PathBuf> {
    let home = env::var_os("HOME")
        .filter(|value| !value.is_empty())
        .ok_or_else(|| anyhow!("HOME is not set"))?;
    Ok(PathBuf::from(home))
}

pub fn config_dir(home: &std::path::Path) -> PathBuf {
    home.join(".config")
}

pub fn hypr_dir(home: &std::path::Path) -> PathBuf {
    config_dir(home).join("hypr")
}

pub fn quickshell_dir(home: &std::path::Path) -> PathBuf {
    config_dir(home).join("quickshell")
}

pub fn applications_dir(home: &std::path::Path) -> PathBuf {
    home.join(".local/share/applications")
}

pub fn path_exists(path: &std::path::Path) -> bool {
    fs::symlink_metadata(path).is_ok()
}
