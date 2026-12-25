use std::collections::{BTreeMap, BTreeSet};
use std::env;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Component, Path, PathBuf};

use anyhow::{anyhow, bail, Context, Result};
use base64::Engine as _;
use chrono::Local;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::assets::write_file_atomic;
use crate::paths;

const FORMAT_NAME: &str = "cyanset";
const FORMAT_VERSION: u32 = 1;

const QUICKSHELL_SETTINGS_FILES: &[&str] = &[
    ".config/quickshell/settings.json",
    ".config/quickshell/themes.json",
    ".config/quickshell/store/settings.json",
    ".config/quickshell/discord/game-presence.conf",
    ".config/quickshell/game-apps.txt",
    ".config/quickshell/soft-brightness.json",
    ".config/quickshell/nightlight.json",
    ".config/quickshell/welcome.json",
    ".config/quickshell/files-prefs.json",
    ".config/quickshell/timetable.json",
    ".config/quickshell/calendar_events.json",
    ".config/quickshell/notification-history.json",
    ".config/quickshell/emoji/recent.json",
    ".config/quickshell/emoji/clipboard.json",
    ".config/quickshell/input/layout.state",
];

const EXTERNAL_SETTINGS_FILES: &[&str] = &[
    ".config/fontconfig/conf.d/99-cyan1de-font.conf",
    ".config/gtk-3.0/settings.ini",
    ".config/gtk-4.0/settings.ini",
];

const SETTINGS_TREES: &[&str] = &[
    ".config/hypr",
    ".config/alacritty",
    ".config/qt6ct",
    ".themes/cyan1de-dark",
    ".themes/cyan1de-light",
];

const FIREFOX_SETTINGS_SUFFIXES: &[&str] = &[
    "/user.js",
    "/chrome/userChrome.css",
    "/chrome/userContent.css",
];

#[derive(Serialize, Deserialize)]
struct CyanSet {
    format: String,
    version: u32,
    created_at: String,
    created_by: String,
    files: BTreeMap<String, CyanSetFile>,
}

#[derive(Serialize, Deserialize)]
struct CyanSetFile {
    encoding: String,
    mode: u32,
    size: u64,
    sha256: String,
    data: String,
}

fn sha256_hex(data: &[u8]) -> String {
    let digest = Sha256::digest(data);
    hex::encode(digest)
}

fn is_safe_relative(path: &str) -> bool {
    if path.is_empty() || path.starts_with('/') || path.contains('\\') {
        return false;
    }
    path.split('/')
        .all(|part| !part.is_empty() && part != "." && part != "..")
        && Path::new(path)
            .components()
            .all(|component| matches!(component, Component::Normal(_)))
}

const FIREFOX_ROOTS: &[&str] = &[".config/mozilla/firefox/", ".mozilla/firefox/"];

fn is_firefox_settings_path(path: &str) -> bool {
    let Some(rest) = FIREFOX_ROOTS
        .iter()
        .find_map(|root| path.strip_prefix(root))
    else {
        return false;
    };
    let Some(slash) = rest.find('/') else {
        return false;
    };
    let profile = &rest[..slash];
    if profile.is_empty() {
        return false;
    }
    FIREFOX_SETTINGS_SUFFIXES.contains(&&rest[slash..])
}

pub fn is_allowed_settings_path(path: &str) -> bool {
    if !is_safe_relative(path) {
        return false;
    }
    if QUICKSHELL_SETTINGS_FILES.contains(&path)
        || EXTERNAL_SETTINGS_FILES.contains(&path)
        || is_firefox_settings_path(path)
    {
        return true;
    }
    SETTINGS_TREES
        .iter()
        .any(|tree| path.starts_with(tree) && path.as_bytes().get(tree.len()) == Some(&b'/'))
}

fn collect_file(home: &Path, relative: &str, files: &mut BTreeSet<String>) -> Result<()> {
    let path = home.join(relative);
    let metadata = match fs::symlink_metadata(&path) {
        Ok(metadata) => metadata,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => return Ok(()),
        Err(error) => return Err(error.into()),
    };
    if metadata.is_file() && !metadata.file_type().is_symlink() {
        files.insert(relative.to_string());
    }
    Ok(())
}

fn collect_tree(home: &Path, relative: &str, files: &mut BTreeSet<String>) -> Result<()> {
    let root = home.join(relative);
    let metadata = match fs::symlink_metadata(&root) {
        Ok(metadata) => metadata,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => return Ok(()),
        Err(error) => return Err(error.into()),
    };
    if metadata.file_type().is_symlink() || !metadata.is_dir() {
        return Ok(());
    }
    collect_tree_inner(home, &root, files)
}

fn collect_tree_inner(home: &Path, dir: &Path, files: &mut BTreeSet<String>) -> Result<()> {
    for entry in fs::read_dir(dir)? {
        let entry = entry?;
        let path = entry.path();
        let metadata = fs::symlink_metadata(&path)?;
        if metadata.file_type().is_symlink() {
            continue;
        }
        if metadata.is_dir() {
            collect_tree_inner(home, &path, files)?;
        } else if metadata.is_file() {
            let relative = path
                .strip_prefix(home)
                .map_err(|_| anyhow!("path {} is outside home", path.display()))?;
            let text = relative
                .components()
                .map(|component| component.as_os_str().to_string_lossy())
                .collect::<Vec<_>>()
                .join("/");
            if is_allowed_settings_path(&text) {
                files.insert(text);
            }
        }
    }
    Ok(())
}

fn collect_firefox_settings(home: &Path, files: &mut BTreeSet<String>) -> Result<()> {
    for root_relative in FIREFOX_ROOTS {
        let root = home.join(root_relative.trim_end_matches('/'));
        let metadata = match fs::symlink_metadata(&root) {
            Ok(metadata) => metadata,
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => continue,
            Err(error) => return Err(error.into()),
        };
        if metadata.file_type().is_symlink() || !metadata.is_dir() {
            continue;
        }
        for entry in fs::read_dir(&root)? {
            let entry = entry?;
            let path = entry.path();
            let profile_meta = fs::symlink_metadata(&path)?;
            if profile_meta.file_type().is_symlink() || !profile_meta.is_dir() {
                continue;
            }
            let Some(name) = entry.file_name().to_str().map(str::to_owned) else {
                continue;
            };
            for suffix in FIREFOX_SETTINGS_SUFFIXES {
                let relative = format!("{root_relative}{name}{suffix}");
                collect_file(home, &relative, files)?;
            }
        }
    }
    Ok(())
}

fn gather_settings(home: &Path) -> Result<BTreeMap<String, CyanSetFile>> {
    let mut relative_paths = BTreeSet::new();
    for relative in QUICKSHELL_SETTINGS_FILES
        .iter()
        .chain(EXTERNAL_SETTINGS_FILES.iter())
    {
        collect_file(home, relative, &mut relative_paths)?;
    }
    for tree in SETTINGS_TREES {
        collect_tree(home, tree, &mut relative_paths)?;
    }
    collect_firefox_settings(home, &mut relative_paths)?;

    let mut files = BTreeMap::new();
    for relative in relative_paths {
        let path = home.join(&relative);
        let bytes = fs::read(&path)
            .with_context(|| format!("unable to read settings file {}", path.display()))?;
        let mode = fs::symlink_metadata(&path)?.permissions().mode() & 0o777;
        files.insert(
            relative,
            CyanSetFile {
                encoding: "base64".to_string(),
                mode,
                size: bytes.len() as u64,
                sha256: sha256_hex(&bytes),
                data: base64::engine::general_purpose::STANDARD.encode(&bytes),
            },
        );
    }
    Ok(files)
}

fn default_file_name() -> String {
    format!("cyan1de-{}.cyanset", Local::now().format("%Y%m%d-%H%M%S"))
}

fn normalize_output_path(output: Option<&Path>) -> Result<PathBuf> {
    let path = match output {
        Some(path) if path.is_dir() => path.join(default_file_name()),
        Some(path) => path.to_path_buf(),
        None => env::current_dir()
            .context("unable to determine current directory")?
            .join(default_file_name()),
    };
    if path.extension().and_then(|ext| ext.to_str()) == Some("cyanset") {
        Ok(path)
    } else {
        let mut name = path.as_os_str().to_os_string();
        name.push(".cyanset");
        Ok(PathBuf::from(name))
    }
}

pub fn backup_settings(home: &Path, output: Option<&Path>, force: bool) -> Result<PathBuf> {
    let files = gather_settings(home)?;
    if files.is_empty() {
        bail!("no cyan1de settings were found under {}", home.display());
    }

    let output = normalize_output_path(output)?;
    if paths::path_exists(&output) && !force {
        bail!(
            "{} already exists (use --force to overwrite)",
            output.display()
        );
    }
    if let Some(parent) = output.parent() {
        if !parent.as_os_str().is_empty() {
            fs::create_dir_all(parent)?;
        }
    }

    let archive = CyanSet {
        format: FORMAT_NAME.to_string(),
        version: FORMAT_VERSION,
        created_at: Local::now().to_rfc3339(),
        created_by: format!("cyanctl {}", env!("CARGO_PKG_VERSION")),
        files,
    };
    let mut json = serde_json::to_string_pretty(&archive)?;
    json.push('\n');
    fs::write(&output, json).with_context(|| format!("unable to write {}", output.display()))?;

    let count = archive.files.len();
    crate::ui::heading("Backup settings");
    crate::ui::ok(&format!(
        "Saved {count} settings file{} to {}",
        if count == 1 { "" } else { "s" },
        output.display()
    ));
    Ok(output)
}

pub fn import_settings(home: &Path, input: &Path) -> Result<usize> {
    let text =
        fs::read_to_string(input).with_context(|| format!("unable to read {}", input.display()))?;
    let archive: CyanSet = serde_json::from_str(&text)
        .with_context(|| format!("{} is not a valid .cyanset file", input.display()))?;
    if archive.format != FORMAT_NAME {
        bail!("unsupported backup format {:?}", archive.format);
    }
    if archive.version != FORMAT_VERSION {
        bail!(
            "unsupported .cyanset version {} (this cyanctl supports version {})",
            archive.version,
            FORMAT_VERSION
        );
    }

    // Validate every entry before touching the current settings.
    let mut restore = Vec::with_capacity(archive.files.len());
    for (relative, file) in &archive.files {
        if !is_allowed_settings_path(relative) {
            bail!("backup contains a path that is not a cyan1de settings file: {relative}");
        }
        if file.encoding != "base64" {
            bail!("unsupported encoding {:?} for {relative}", file.encoding);
        }
        let bytes = base64::engine::general_purpose::STANDARD
            .decode(&file.data)
            .with_context(|| format!("invalid base64 data for {relative}"))?;
        if bytes.len() as u64 != file.size {
            bail!("size mismatch for {relative}");
        }
        let digest = sha256_hex(&bytes);
        if digest != file.sha256 {
            bail!("checksum mismatch for {relative}");
        }
        restore.push((relative.clone(), bytes, file.mode));
    }

    if restore.is_empty() {
        bail!("{} does not contain any settings files", input.display());
    }

    for (relative, bytes, mode) in &restore {
        let destination = home.join(relative);
        write_file_atomic(&destination, bytes, *mode)
            .with_context(|| format!("unable to restore {relative}"))?;
    }
    let migrated_autostart = crate::install::migrate_legacy_autostart(home)?;

    crate::ui::heading("Import settings");
    crate::ui::ok(&format!(
        "Restored {} settings file{} from {}",
        restore.len(),
        if restore.len() == 1 { "" } else { "s" },
        input.display()
    ));
    if migrated_autostart {
        crate::ui::note("Removed legacy cyan1de app launches from Hyprland autostart.");
    }
    crate::ui::note("Reload Hyprland or log out and back in to apply all imported settings.");
    Ok(restore.len())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn temp_home(label: &str) -> PathBuf {
        let stamp = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = env::temp_dir().join(format!(
            "cyanctl-backup-test-{label}-{}-{stamp}",
            std::process::id()
        ));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn allowed_settings_paths_are_strict() {
        assert!(is_allowed_settings_path(".config/quickshell/settings.json"));
        assert!(is_allowed_settings_path(".config/hypr/hyprland/input.lua"));
        assert!(is_allowed_settings_path(
            ".config/quickshell/emoji/recent.json"
        ));
        assert!(is_allowed_settings_path(
            ".mozilla/firefox/abc.default/user.js"
        ));
        assert!(is_allowed_settings_path(
            ".mozilla/firefox/abc.default/chrome/userChrome.css"
        ));
        assert!(is_allowed_settings_path(
            ".config/mozilla/firefox/abc.default/user.js"
        ));
        assert!(is_allowed_settings_path(
            ".config/mozilla/firefox/abc.default/chrome/userContent.css"
        ));
        assert!(is_allowed_settings_path(
            ".config/qt6ct/colors/noctalia.conf"
        ));
        assert!(!is_allowed_settings_path("../escape"));
        assert!(!is_allowed_settings_path("/etc/passwd"));
        assert!(!is_allowed_settings_path(".config/hyprland/evil"));
        assert!(!is_allowed_settings_path(".config/quickshell/evil.json"));
        assert!(!is_allowed_settings_path(".mozilla/firefox/../user.js"));
        assert!(!is_allowed_settings_path(
            ".mozilla/firefox/abc.default/other.js"
        ));
    }

    #[test]
    fn backup_and_import_roundtrip() {
        let home = temp_home("roundtrip");
        let settings = home.join(".config/quickshell/settings.json");
        let hypr = home.join(".config/hypr/hyprland/input.lua");
        let firefox = home.join(".mozilla/firefox/test.default/user.js");
        fs::create_dir_all(settings.parent().unwrap()).unwrap();
        fs::create_dir_all(hypr.parent().unwrap()).unwrap();
        fs::create_dir_all(firefox.parent().unwrap()).unwrap();
        fs::write(&settings, b"{\"themeMode\":\"dark\"}\n").unwrap();
        fs::write(&hypr, b"return { sensitivity = 1.0 }\n").unwrap();
        fs::write(&firefox, b"// cyan1de\n").unwrap();

        let output = home.join("backup.cyanset");
        let saved = backup_settings(&home, Some(&output), false).unwrap();
        assert_eq!(saved, output);
        let archive = fs::read_to_string(&output).unwrap();
        assert!(archive.contains(".config/quickshell/settings.json"));
        assert!(archive.contains(".config/hypr/hyprland/input.lua"));
        assert!(archive.contains(".mozilla/firefox/test.default/user.js"));

        fs::write(&settings, b"{\"themeMode\":\"light\"}\n").unwrap();
        fs::write(&hypr, b"return { sensitivity = 0.5 }\n").unwrap();
        fs::remove_file(&firefox).unwrap();
        let restored = import_settings(&home, &output).unwrap();
        assert_eq!(restored, 3);
        assert_eq!(
            fs::read_to_string(&settings).unwrap(),
            "{\"themeMode\":\"dark\"}\n"
        );
        assert_eq!(
            fs::read_to_string(&hypr).unwrap(),
            "return { sensitivity = 1.0 }\n"
        );
        assert_eq!(fs::read_to_string(&firefox).unwrap(), "// cyan1de\n");

        fs::remove_dir_all(&home).unwrap();
    }

    #[test]
    fn import_migrates_legacy_autostart_apps() {
        let home = temp_home("legacy-autostart");
        let autostart = home.join(".config/hypr/hyprland/autostart.lua");
        fs::create_dir_all(autostart.parent().unwrap()).unwrap();
        fs::write(
            &autostart,
            "hl.on(\"hyprland.start\", function ()\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c topbar -d\")\n\
             \x20   hl.exec_cmd(\"env QSG_RENDER_LOOP=threaded qs -c settings -d\")\n\
             \x20   hl.exec_cmd(\"qs -c osd -d\")\n\
             \x20   hl.exec_cmd(\"qs -c welcome -d\")\n\
             end)\n",
        )
        .unwrap();
        let output = home.join("backup.cyanset");
        backup_settings(&home, Some(&output), false).unwrap();
        fs::remove_file(&autostart).unwrap();

        import_settings(&home, &output).unwrap();
        let restored = fs::read_to_string(&autostart).unwrap();
        assert!(restored.contains("~/.config/quickshell/shared/qs-run.sh -c topbar -d"));
        assert!(restored.contains("~/.config/quickshell/welcome/autostart.sh"));
        assert!(!restored.contains("qs -c settings"));
        assert!(!restored.contains("qs -c osd"));
        assert!(!restored.contains("qs -c welcome"));
        fs::remove_dir_all(&home).unwrap();
    }

    #[test]
    fn import_rejects_tampered_archive() {
        let home = temp_home("tamper");
        let settings = home.join(".config/quickshell/settings.json");
        fs::create_dir_all(settings.parent().unwrap()).unwrap();
        fs::write(&settings, b"{}\n").unwrap();
        let output = home.join("backup.cyanset");
        backup_settings(&home, Some(&output), false).unwrap();

        let mut archive: CyanSet =
            serde_json::from_str(&fs::read_to_string(&output).unwrap()).unwrap();
        let entry = archive
            .files
            .get_mut(".config/quickshell/settings.json")
            .unwrap();
        entry.data = base64::engine::general_purpose::STANDARD.encode(b"tampered");
        entry.size = b"tampered".len() as u64;
        fs::write(&output, serde_json::to_string(&archive).unwrap()).unwrap();
        assert!(import_settings(&home, &output).is_err());

        fs::remove_dir_all(&home).unwrap();
    }
}
