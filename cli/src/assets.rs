use std::fs;
use std::os::unix::fs::{symlink, PermissionsExt};
use std::path::{Path, PathBuf};

use anyhow::{anyhow, Context, Result};

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum AssetKind {
    Dir,
    File,
    Symlink,
}

pub struct EmbeddedAsset {
    pub path: &'static str,
    pub kind: AssetKind,
    pub mode: u32,
    pub link: &'static str,
    pub data: &'static [u8],
}

include!(concat!(env!("OUT_DIR"), "/embedded_assets.rs"));

/// Map an embedded `config/` relative path to its installed home-relative path.
pub fn asset_destination(home: &Path, asset_path: &str) -> Option<PathBuf> {
    if !asset_path.contains('/') {
        // Top-level containers (applications, hypr, quickshell) are implicit.
        return None;
    }
    if let Some(rest) = asset_path.strip_prefix("applications/") {
        return Some(home.join(".local/share/applications").join(rest));
    }
    if let Some(rest) = asset_path.strip_prefix("hypr/") {
        return Some(home.join(".config/hypr").join(rest));
    }
    if let Some(rest) = asset_path.strip_prefix("quickshell/") {
        return Some(home.join(".config/quickshell").join(rest));
    }
    None
}

/// Settings that belong to the user and must survive repair/update.
pub fn is_user_setting_asset(asset_path: &str) -> bool {
    asset_path.starts_with("hypr/")
        || asset_path == "quickshell/settings.json"
        || asset_path == "quickshell/discord/game-presence.conf"
}

pub fn remove_existing(path: &Path) -> Result<()> {
    let metadata = match fs::symlink_metadata(path) {
        Ok(metadata) => metadata,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => return Ok(()),
        Err(error) => return Err(error.into()),
    };
    if metadata.is_dir() && !metadata.file_type().is_symlink() {
        fs::remove_dir_all(path)?;
    } else {
        fs::remove_file(path)?;
    }
    Ok(())
}

pub fn write_file_atomic(path: &Path, data: &[u8], mode: u32) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)
            .with_context(|| format!("unable to create {}", parent.display()))?;
    }
    if let Ok(metadata) = fs::symlink_metadata(path) {
        if metadata.is_dir() && !metadata.file_type().is_symlink() {
            fs::remove_dir_all(path)?;
        } else if metadata.file_type().is_symlink() {
            fs::remove_file(path)?;
        }
    }
    let file_name = path
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or_else(|| anyhow!("invalid destination path {}", path.display()))?;
    let temp = path.with_file_name(format!(".{file_name}.cyanctl-tmp"));
    fs::write(&temp, data).with_context(|| format!("unable to write {}", temp.display()))?;
    fs::set_permissions(&temp, fs::Permissions::from_mode(mode & 0o777))?;
    if let Err(error) = fs::rename(&temp, path) {
        let _ = fs::remove_file(&temp);
        return Err(error).with_context(|| format!("unable to write {}", path.display()));
    }
    Ok(())
}

fn write_symlink(path: &Path, target: &str) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    remove_existing(path)?;
    symlink(target, path)
        .with_context(|| format!("unable to create symlink {}", path.display()))?;
    Ok(())
}

fn ensure_dir(path: &Path) -> Result<()> {
    match fs::symlink_metadata(path) {
        Ok(metadata) if metadata.is_dir() && !metadata.file_type().is_symlink() => Ok(()),
        Ok(_) => {
            remove_existing(path)?;
            fs::create_dir_all(path)?;
            Ok(())
        }
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
            fs::create_dir_all(path)?;
            Ok(())
        }
        Err(error) => Err(error.into()),
    }
}

pub fn install_assets(home: &Path) -> Result<usize> {
    let mut installed = 0usize;
    for asset in ASSETS {
        let Some(dest) = asset_destination(home, asset.path) else {
            continue;
        };
        match asset.kind {
            AssetKind::Dir => ensure_dir(&dest)?,
            AssetKind::File => write_file_atomic(&dest, asset.data, asset.mode)?,
            AssetKind::Symlink => write_symlink(&dest, asset.link)?,
        }
        installed += 1;
    }
    ensure_scripts_executable(home, false)?;
    Ok(installed)
}

pub fn ensure_scripts_executable(home: &Path, dry_run: bool) -> Result<usize> {
    let quickshell = home.join(".config/quickshell");
    if !quickshell.is_dir() {
        return Ok(0);
    }
    let mut fixed = 0usize;
    fix_script_modes(&quickshell, dry_run, &mut fixed)?;
    Ok(fixed)
}

fn fix_script_modes(dir: &Path, dry_run: bool, fixed: &mut usize) -> Result<()> {
    for entry in fs::read_dir(dir)? {
        let entry = entry?;
        let path = entry.path();
        let metadata = fs::symlink_metadata(&path)?;
        if metadata.file_type().is_symlink() {
            continue;
        }
        if metadata.is_dir() {
            fix_script_modes(&path, dry_run, fixed)?;
            continue;
        }
        if !metadata.is_file() {
            continue;
        }
        let is_script = matches!(
            path.extension().and_then(|ext| ext.to_str()),
            Some("sh") | Some("py")
        );
        if !is_script {
            continue;
        }
        let mode = metadata.permissions().mode() & 0o777;
        if mode & 0o111 == 0 {
            *fixed += 1;
            if !dry_run {
                fs::set_permissions(&path, fs::Permissions::from_mode(mode | 0o111))?;
            }
        }
    }
    Ok(())
}

#[derive(Default)]
pub struct RepairReport {
    pub checked: usize,
    pub repaired: usize,
    pub preserved_settings: usize,
    pub permissions_fixed: usize,
    pub repaired_paths: Vec<String>,
}

pub fn repair_installation(home: &Path, dry_run: bool) -> Result<RepairReport> {
    let mut report = RepairReport::default();

    for asset in ASSETS {
        let Some(dest) = asset_destination(home, asset.path) else {
            continue;
        };
        report.checked += 1;

        match asset.kind {
            AssetKind::Dir => {
                let exists = fs::symlink_metadata(&dest)
                    .map(|metadata| metadata.is_dir() && !metadata.file_type().is_symlink())
                    .unwrap_or(false);
                if !exists {
                    report.repaired += 1;
                    report.repaired_paths.push(asset.path.to_string());
                    if !dry_run {
                        ensure_dir(&dest)?;
                    }
                }
            }
            AssetKind::Symlink => {
                let current = fs::read_link(&dest).ok();
                if current.as_deref() != Some(Path::new(asset.link)) {
                    report.repaired += 1;
                    report.repaired_paths.push(asset.path.to_string());
                    if !dry_run {
                        write_symlink(&dest, asset.link)?;
                    }
                }
            }
            AssetKind::File => {
                let preserved = is_user_setting_asset(asset.path);
                let metadata = fs::symlink_metadata(&dest).ok();
                let exists_as_file = metadata
                    .as_ref()
                    .map(|metadata| metadata.is_file() && !metadata.file_type().is_symlink())
                    .unwrap_or(false);

                if preserved && exists_as_file {
                    report.preserved_settings += 1;
                    continue;
                }

                let content_matches = exists_as_file
                    && fs::read(&dest)
                        .map(|current| current == asset.data)
                        .unwrap_or(false);
                if content_matches {
                    continue;
                }

                report.repaired += 1;
                report.repaired_paths.push(asset.path.to_string());
                if !dry_run {
                    write_file_atomic(&dest, asset.data, asset.mode)?;
                }
            }
        }
    }

    report.permissions_fixed = if dry_run {
        count_non_executable_scripts(&home.join(".config/quickshell"))?
    } else {
        ensure_scripts_executable(home, false)?
    };

    Ok(report)
}

fn count_non_executable_scripts(dir: &Path) -> Result<usize> {
    if !dir.is_dir() {
        return Ok(0);
    }
    let mut count = 0usize;
    for entry in fs::read_dir(dir)? {
        let entry = entry?;
        let path = entry.path();
        let metadata = fs::symlink_metadata(&path)?;
        if metadata.file_type().is_symlink() {
            continue;
        }
        if metadata.is_dir() {
            count += count_non_executable_scripts(&path)?;
            continue;
        }
        let is_script = matches!(
            path.extension().and_then(|ext| ext.to_str()),
            Some("sh") | Some("py")
        );
        if is_script && metadata.permissions().mode() & 0o111 == 0 {
            count += 1;
        }
    }
    Ok(count)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn embeds_all_ui_sound_effects() {
        for name in [
            "apply.wav",
            "backspace.wav",
            "calendaractionopen.wav",
            "calendartimetable.wav",
            "checkuncheck.wav",
            "genericbuttonpress.wav",
            "lock.wav",
            "lowbattery.mp3",
            "notification.wav",
            "opencloseqsapplet.wav",
            "slidersnap.wav",
            "tabselect.wav",
            "toggleoff.wav",
            "toggleon-and-enter.wav",
            "type.wav",
            "unlock.wav",
            "workspaceswitch.wav",
        ] {
            let path = format!("quickshell/shared/sfx/{name}");
            let asset = ASSETS
                .iter()
                .find(|asset| asset.path == path)
                .unwrap_or_else(|| panic!("missing embedded sound effect {path}"));
            assert!(asset.kind == AssetKind::File);
            assert!(!asset.data.is_empty());
        }
    }
}
